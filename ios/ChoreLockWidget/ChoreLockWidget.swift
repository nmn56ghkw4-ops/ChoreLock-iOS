import AppIntents
import Foundation
import SwiftUI
import WidgetKit

import UIKit

enum WidgetPalette {
    static let sheet: UIImage = {
        let side = 512
        var seed: UInt64 = 0xA371C8
        func random() -> Double {
            seed = seed &* 6364136223846793005 &+ 1
            return Double(seed >> 32) / 4294967296.0
        }
        var pulp = (0..<(side * side)).map { _ in 14 * (random() + random() - 1) }
        for (step, strength) in [(4, 12.0), (16, 8.0), (64, 9.0)] {
            let n = side / step
            let knots = (0..<(n * n)).map { _ in (random() - 0.5) * strength }
            for y in 0..<side {
                let top = y / step * n
                let bottom = (top + n) % knots.count
                let v = Double(y % step) / Double(step)
                for x in 0..<side {
                    let left = x / step
                    let right = (left + 1) % n
                    let u = Double(x % step) / Double(step)
                    let a = knots[top + left] * (1 - u) + knots[top + right] * u
                    let b = knots[bottom + left] * (1 - u) + knots[bottom + right] * u
                    pulp[y * side + x] += a * (1 - v) + b * v
                }
            }
        }
        for _ in 0..<1600 {
            let x = random() * Double(side), y = random() * Double(side)
            let angle = random() * .pi
            let length = 3 + Int(random() * 14)
            let tone = (random() - 0.58) * 38
            for i in 0..<length {
                let col = Int(x + cos(angle) * Double(i) + Double(side)) % side
                let row = Int(y + sin(angle) * Double(i)) % side
                pulp[row * side + col] += tone * sin(.pi * Double(i) / Double(length))
            }
        }
        var pixels = [UInt8]()
        pixels.reserveCapacity(side * side * 4)
        for grain in pulp {
            pixels.append(UInt8(clamping: 249 + Int(grain)))
            pixels.append(UInt8(clamping: 237 + Int(grain * 1.13)))
            pixels.append(UInt8(clamping: 212 + Int(grain * 1.35)))
            pixels.append(255)
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let image = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return UIImage() }
        return UIImage(cgImage: image, scale: 2, orientation: .up)
    }()
    static let plum = Color(red: 0.37, green: 0.24, blue: 0.36)
    static let blue = Color(red: 0.14, green: 0.31, blue: 0.44)
    static let mint = Color(red: 0.63, green: 0.83, blue: 0.72)
    static let lightBg = Color(red: 244/255.0, green: 233/255.0, blue: 210/255.0)
    static let darkBg = Color(red: 13/255.0, green: 14/255.0, blue: 17/255.0)

    static let lightCard = Color(red: 255/255.0, green: 249/255.0, blue: 235/255.0)
    static let darkCard = Color(red: 20/255.0, green: 22/255.0, blue: 27/255.0)

    static let lightInk = Color(red: 0.149, green: 0.173, blue: 0.141)
    static let darkInk = Color(red: 230/255.0, green: 229/255.0, blue: 224/255.0)

    static let lightMuted = Color(red: 0.365, green: 0.345, blue: 0.298)
    static let darkMuted = Color(red: 161/255.0, green: 166/255.0, blue: 176/255.0)

    static let terracotta = Color(red: 169/255.0, green: 71/255.0, blue: 47/255.0)
    static let sage = Color(red: 38/255.0, green: 95/255.0, blue: 73/255.0)
    static let amber = Color(red: 230/255.0, green: 167/255.0, blue: 53/255.0)
    static let crimson = Color(red: 0.835, green: 0.267, blue: 0.235)

    static let background = lightBg
    static let card = lightCard
    static let ink = lightInk
    static let muted = lightMuted
    static let dotInactive = Color(red: 0.831, green: 0.788, blue: 0.694)
}

struct ChoreLockEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct ChoreLockProvider: TimelineProvider {
    func placeholder(in context: Context) -> ChoreLockEntry {
        ChoreLockEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (ChoreLockEntry) -> Void) {
        if context.isPreview {
            completion(ChoreLockEntry(date: Date(), snapshot: WidgetStatusLoader.loadCachedSnapshot() ?? .placeholder))
            return
        }
        Task {
            let snapshot: WidgetSnapshot
            if WidgetTabStorage.takeNavigationRefresh(), let cached = WidgetStatusLoader.loadCachedSnapshot() {
                snapshot = cached
            } else if let status = await WidgetStatusLoader.fetchStatus() {
                snapshot = WidgetSnapshot(status: status)
            } else {
                snapshot = WidgetStatusLoader.loadCachedSnapshot() ?? .placeholder
            }
            completion(ChoreLockEntry(date: Date(), snapshot: snapshot))
        }
    }

    /// Deadline-driven multi-entry timeline + trustworthy offline cache (never replaces real data with fake chores).
    func getTimeline(in context: Context, completion: @escaping (Timeline<ChoreLockEntry>) -> Void) {
        Task {
            let now = Date()
            let snapshot: WidgetSnapshot
            if WidgetTabStorage.takeNavigationRefresh(), let cached = WidgetStatusLoader.loadCachedSnapshot() {
                snapshot = cached
            } else if let status = await WidgetStatusLoader.fetchStatus() {
                snapshot = WidgetSnapshot(status: status)
            } else {
                snapshot = WidgetStatusLoader.loadCachedSnapshot() ?? .placeholder
            }

            var entries: [ChoreLockEntry] = [ChoreLockEntry(date: now, snapshot: snapshot)]
            let deadlines = snapshot.upcomingDeadlines(after: now)
            for dt in deadlines {
                entries.append(ChoreLockEntry(date: dt, snapshot: snapshot))
            }

            let nextRefresh: Date
            if let soonest = deadlines.first, soonest < now.addingTimeInterval(15 * 60) {
                nextRefresh = soonest.addingTimeInterval(5)
            } else {
                nextRefresh = now.addingTimeInterval(15 * 60)
            }
            let midnight = Calendar.current.dateInterval(of: .day, for: now)?.end ?? nextRefresh
            let refresh = snapshot.unavailable || snapshot.isStaleOffline ? now.addingTimeInterval(60) : nextRefresh
            completion(Timeline(entries: entries.filter { $0.date < midnight }, policy: .after(min(refresh, midnight))))
        }
    }
}

// MARK: - Home Screen Widget (Small / Medium / Large)

struct ChoreLockWidgetEntryView: View {
    let entry: ChoreLockEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    var pinned: String? = nil

    private var isAccented: Bool { renderingMode != .fullColor }


    private var primaryText: Color {
        if isAccented { return .primary }
        return WidgetPalette.lightInk
    }

    private var secondaryText: Color {
        if isAccented { return .secondary }
        return WidgetPalette.lightMuted
    }

    private var rowFill: Color {
        if isAccented { return Color.primary.opacity(0.08) }
        return WidgetPalette.lightCard
    }

    private var rowBorder: Color {
        if isAccented { return Color.primary.opacity(0.18) }
        return WidgetPalette.lightInk.opacity(0.08)
    }

    private var activeTabFill: Color {
        if isAccented { return Color.primary.opacity(0.22) }
        return WidgetPalette.terracotta
    }

    private var activeTabBorder: Color {
        if isAccented { return Color.primary.opacity(0.45) }
        return WidgetPalette.terracotta.opacity(0.55)
    }

    private var ringTrack: Color {
        if isAccented { return Color.primary.opacity(0.22) }
        return WidgetPalette.dotInactive
    }

    var body: some View {
        Group {
            if entry.snapshot.unavailable {
                VStack(spacing: 6) {
                    Text("ChoreLock").font(.headline)
                    Text("Today’s data unavailable").font(.caption)
                    Link("Open ChoreLock", destination: openTabURL(for: "chores"))
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
            switch family {
            case .systemSmall:
                smallView
            case .systemLarge, .systemExtraLarge:
                tabbedView(isLarge: true)
            default:
                tabbedView(isLarge: family != .systemMedium)
            }
            }
        }
        .foregroundStyle(primaryText)
        .widgetURL(openTabURL(for: pinned ?? entry.snapshot.activeTab))
        .containerBackground(for: .widget) {
            if isAccented {
                Color.clear
            } else {
                WidgetPalette.lightBg.overlay { Image(uiImage: WidgetPalette.sheet).resizable(resizingMode: .tile).opacity(0.78).accessibilityHidden(true) }
            }
        }
    }

    // MARK: - Small Widget

    private var smallView: some View {
        let s = entry.snapshot
        let top = s.isActuallyFinished ? nil : s.chores.first
        return VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .top) {
                scoreRing(score: s.score100, size: 48, lineWidth: 4.5)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    if let active = s.activeTimer {
                        Text(timerInterval: Date()...active.target, countsDown: true)
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(isAccented ? Color.primary : WidgetPalette.crimson)
                    } else if s.isOffDay {
                        badgePill("OFF DAY", color: WidgetPalette.amber)
                    } else {
                        Text(s.isActuallyFinished ? "Done" : "\(s.totalOpenCount) due")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(secondaryText)
                    }
                    Text("\(formatDots(s.earnedDots))/\(s.targetDots)d")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(secondaryText)
                }
            }

            if !s.kitchenPrompt.isEmpty {
                Link(destination: ChoreLockSharedConfig.kitchenURL) {
                    Text(s.kitchenPrompt)
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(primaryText)
                        .lineLimit(2)
                        .padding(6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(cardBackground(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            } else if let top {
                choreRow(top, compact: true)
            } else if s.journalRequiredTonight {
                Link(destination: ChoreLockSharedConfig.journalURL) {
                    Label("Journal tonight", systemImage: "book.closed.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(primaryText)
                        .padding(7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(cardBackground(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(isAccented ? Color.primary : WidgetPalette.sage)
                    Text("All cleared")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(primaryText)
                }
                .padding(.vertical, 4)
            }

            if let stale = s.offlineAgeLabel {
                Text(stale)
                    .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(secondaryText)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - Tabbed Medium & Large Widget

    private func tabbedView(isLarge: Bool) -> some View {
        let s = entry.snapshot
        let tab = pinned ?? s.activeTab
        return VStack(alignment: .leading, spacing: isLarge ? 8 : 5) {
            HStack(spacing: 5) {
                if pinned != nil {
                    Text(tab.uppercased()).font(.headline.monospaced()).tracking(1.2)
                        .foregroundStyle(isAccented ? primaryText : WidgetPalette.terracotta)
                } else {
                tabButton(id: "chores", label: "Chores", count: s.isActuallyFinished ? 0 : s.totalOpenCount, active: tab == "chores")
                tabButton(id: "life", label: "Life", count: s.lifeTodos.count, active: tab == "life")
                tabButton(id: "shop", label: "Shop", count: nil, active: tab == "shop")
                }
                Spacer(minLength: 2)
                Link(destination: openTabURL(for: tab)) {
                    HStack(spacing: 3) {
                        if let active = s.activeTimer {
                            Text(timerInterval: Date()...active.target, countsDown: true)
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .monospacedDigit()
                        } else if tab == "chores" {
                            Text("\(s.score100)/100")
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        } else {
                            Text("Open")
                                .font(.system(size: 10.5, weight: .bold))
                        }
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8.5, weight: .bold))
                    }
                    .foregroundStyle(primaryText)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(rowFill)
                            .overlay(Capsule().strokeBorder(rowBorder, lineWidth: 0.75))
                    )
                }
                .buttonStyle(.plain)
            }

            switch tab {
            case "life":
                lifeTabBody(snapshot: s, isLarge: isLarge)
            case "shop":
                shopTabBody(snapshot: s, isLarge: isLarge)
            default:
                choresTabBody(snapshot: s, isLarge: isLarge)
            }
        }
    }

    // MARK: - Chores Tab (Shortest Path + 5/10/20m Picker + Paged List)

    private func choresTabBody(snapshot s: WidgetSnapshot, isLarge: Bool) -> some View {
        let budget = isLarge && !s.isActuallyFinished ? s.selectedMinutes : 0
        let combo: (items: [WidgetChoreRow], totalMinutes: Int, clearsEssential: Bool) = budget > 0
            ? s.timeBudgetCombo(minutes: budget, altIndex: s.comboAltIndex)
            : (items: [], totalMinutes: 0, clearsEssential: false)
        let items = budget > 0 ? combo.items : (s.isActuallyFinished ? [] : s.chores)
        let pageSize = isLarge ? (family == .systemLarge ? 4 : 6) : 2
        let totalPages = max(1, (items.count + pageSize - 1) / pageSize)
        let page = s.choresPage % totalPages
        let visible = budget > 0 ? Array(items.prefix(3)) : Array(items.dropFirst(page * pageSize).prefix(pageSize))

        return VStack(alignment: .leading, spacing: isLarge ? 6 : 5) {
            if isLarge && s.isActuallyFinished {
                completedDay(s)
            } else {
            if isLarge {
                // Shortest-path + Momentum + Weekly Forecast card
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 9) {
                        scoreRing(score: s.score100, size: 38, lineWidth: 4)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.shortestPathSummary)
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundStyle(primaryText)
                                .lineLimit(1)
                            HStack(spacing: 6) {
                                Text(s.weeklyForecastLine)
                                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(secondaryText)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                                if let stale = s.offlineAgeLabel {
                                    Text(stale)
                                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                                        .foregroundStyle(secondaryText)
                                }
                            }
                        }
                    }
                    if s.hasMomentum { momentumGrid(days: s.momentumDays, columns: 15, dotSize: 5, spacing: 3.5) }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(cardBackground(cornerRadius: 10))

                // Interactive "I have 5 / 10 / 20 min" smart decision picker
                HStack(spacing: 5) {
                    Text("HAVE:")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(secondaryText)
                    ForEach([5, 10, 20], id: \.self) { mins in
                        let selected = s.selectedMinutes == mins
                        Button(intent: SelectTimeBudgetIntent(minutes: mins)) {
                            Text("\(mins)m")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .foregroundStyle(selected ? primaryText : secondaryText)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(
                                    Capsule()
                                        .fill(selected ? activeTabFill : rowFill)
                                        .overlay(Capsule().strokeBorder(selected ? activeTabBorder : rowBorder, lineWidth: 0.75))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    if budget > 0 {
                        Button(intent: SelectTimeBudgetIntent(minutes: budget, cycleAlt: true)) {
                            Label("Another", systemImage: "arrow.triangle.2.circlepath")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(primaryText)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(cardBackground(cornerRadius: 9))
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 0)
                    if s.journalRequiredTonight {
                        Link(destination: ChoreLockSharedConfig.journalURL) {
                            Label("Journal", systemImage: "book.closed.fill")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(isAccented ? Color.primary : WidgetPalette.amber)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(cardBackground(cornerRadius: 9))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !s.kitchenPrompt.isEmpty && !isLarge {
                Link(destination: ChoreLockSharedConfig.kitchenURL) {
                    HStack(spacing: 5) {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(isAccented ? Color.primary : WidgetPalette.terracotta)
                        Text(s.kitchenPrompt)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(primaryText)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(cardBackground(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }

            if visible.isEmpty && budget > 0 {
                Text("Nothing fits this window. Tap the selected time to see all chores.")
                    .font(.caption).foregroundStyle(secondaryText)
                Spacer(minLength: 0)
            } else if visible.isEmpty {
                Spacer(minLength: 0)
                if s.journalRequiredTonight {
                    Link(destination: ChoreLockSharedConfig.journalURL) {
                        HStack(spacing: 6) {
                            Image(systemName: "book.closed.fill")
                                .foregroundStyle(isAccented ? Color.primary : WidgetPalette.amber)
                            Text("Essentials clear · Journal tonight")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(primaryText)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                } else if !s.requirementsRemaining.isEmpty {
                    Link(destination: openTabURL(for: "chores")) {
                        Text("Remaining: \(s.requirementsRemaining.joined(separator: ", "))")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(primaryText)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                } else {
                    Link(destination: openTabURL(for: "chores")) {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.seal.fill")
                                .foregroundStyle(isAccented ? Color.primary : WidgetPalette.sage)
                            Text(s.offlineAgeLabel ?? (s.isActuallyFinished ? "Today is done" : s.shortestPathSummary))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(primaryText)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            } else {
                VStack(spacing: isLarge ? 5 : 4) {
                    ForEach(visible) { row in
                        choreRow(row, compact: false)
                    }
                }
                Spacer(minLength: 0)
                if family == .systemLarge && visible.count == 1 && s.kitchenPrompt.isEmpty, let upcoming = s.agenda.first {
                    Text("COMING UP").font(.caption2.bold()).tracking(1.2).foregroundStyle(secondaryText)
                    agendaCard(upcoming, featured: false)
                }
                paginationFooter(
                    tab: "chores",
                    page: page,
                    totalPages: budget > 0 ? 1 : totalPages,
                    leftLabel: budget > 0
                        ? "Fits \(budget)m (~\(combo.totalMinutes)m\(combo.clearsEssential ? " · clears essential" : ""))"
                        : (s.offlineAgeLabel ?? s.shortestPathSummary)
                )
            }
            }
        }
    }

    private func completedDay(_ s: WidgetSnapshot) -> some View {
        let capacity = family == .systemLarge ? 3 : 7
        return VStack(alignment: .leading, spacing: 7) {
            Link(destination: openTabURL(for: "chores")) {
                HStack(spacing: 14) {
                    Image(systemName: "checkmark.seal.fill").font(.system(size: 32))
                        .foregroundStyle(isAccented ? Color.primary : WidgetPalette.amber)
                        .widgetAccentable()
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Today is done").font(.title3.bold())
                        Text(s.weeklyForecastLine).font(.caption).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(isAccented ? Color.primary : Color.white)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 16).fill(isAccented ? Color.primary.opacity(0.18) : WidgetPalette.sage))
            }.buttonStyle(.plain)
            if !s.agenda.isEmpty {
                Text("COMING UP").font(.caption2.bold()).tracking(1.3).foregroundStyle(secondaryText)
                ForEach(Array(s.agenda.prefix(capacity))) { item in
                    agendaCard(item, featured: false)
                }
            }
            Spacer(minLength: 0)
            if let age = s.offlineAgeLabel { Text(age).font(.caption2).foregroundStyle(secondaryText) }
        }
    }

    // MARK: - Life Tab (Paged + Snooze)

    private func agendaCard(_ event: WidgetAgendaItem, featured: Bool) -> some View {
        let chore = event.source == "chore" || event.source == "daily"
        let fill = chore ? WidgetPalette.plum : (event.source == "life" ? WidgetPalette.blue : WidgetPalette.amber)
        let ink = isAccented ? primaryText : (event.source == "calendar" ? WidgetPalette.lightInk : Color.white)
        return Link(destination: openTabURL(for: chore ? "chores" : "life")) {
            HStack(spacing: 10) {
                Image(systemName: chore ? "checklist" : (event.source == "life" ? "bookmark" : "calendar"))
                    .font(.system(size: featured ? 20 : 14, weight: .semibold))
                    .foregroundStyle(ink)
                    .widgetAccentable()
                VStack(alignment: .leading, spacing: 3) {
                    Text(event.time.isEmpty ? event.day : event.day + "  ·  " + event.time)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(ink)
                    Text(event.title)
                        .font(.system(size: featured ? 16 : 13, weight: .semibold, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.78)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption2.bold()).opacity(0.65)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 12).frame(height: featured ? 55 : 41)
            .background(RoundedRectangle(cornerRadius: 13).fill(isAccented ? Color.primary.opacity(featured ? 0.2 : 0.08) : fill))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }

    private func lifeTabBody(snapshot s: WidgetSnapshot, isLarge: Bool) -> some View {
        let tall = isLarge && family != .systemLarge
        let slots = tall ? 8 : 4
        let pageSize = isLarge ? slots : 2
        let items = s.lifeTodos
        let events = s.agenda.filter { $0.source != "life" }
        let totalPages = max(1, (items.count + pageSize - 1) / pageSize)
        let page = s.lifePage % totalPages
        let visible = Array(items.dropFirst(page * pageSize).prefix(pageSize))
        let extras = max(0, slots - max(1, visible.count))

        return VStack(alignment: .leading, spacing: isLarge ? 6 : 5) {
            if isLarge, let event = events.first {
                agendaCard(event, featured: true)
            }
            if items.isEmpty {
                Link(destination: openTabURL(for: "life")) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .foregroundStyle(isAccented ? Color.primary : WidgetPalette.sage)
                        Text("No open Life tasks")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(primaryText)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            } else {
                VStack(spacing: isLarge ? 6 : 5) {
                    ForEach(visible) { row in
                        todoRow(row)
                    }
                }
            }
            if isLarge && extras > 0 && events.count > 1 {
                Text("COMING UP").font(.system(size: 10, weight: .bold)).tracking(1.2)
                    .foregroundStyle(secondaryText)
                ForEach(Array(events.dropFirst().prefix(extras))) { event in
                    agendaCard(event, featured: false)
                }
            }
            Spacer(minLength: 0)
            if !items.isEmpty {
                paginationFooter(
                    tab: "life",
                    page: page,
                    totalPages: totalPages,
                    leftLabel: s.offlineAgeLabel ?? "\(items.count) open task\(items.count == 1 ? "" : "s")"
                )
            }
        }
    }

    // MARK: - Shop Tab (4 Most Recently Used / Updated Lists as Tappable Cards)

    private func shopTabBody(snapshot s: WidgetSnapshot, isLarge: Bool) -> some View {
        let cards = s.recentShopCards
        let gridCols = [
            GridItem(.flexible(), spacing: 7),
            GridItem(.flexible(), spacing: 7)
        ]

        return VStack(alignment: .leading, spacing: 6) {
            if cards.isEmpty {
                Spacer(minLength: 0)
                Link(destination: openTabURL(for: "shop")) {
                    Text("No active shopping lists")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(primaryText)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
            } else {
                LazyVGrid(columns: gridCols, spacing: 7) {
                    ForEach(Array(cards.prefix(4).enumerated()), id: \.element.id) { index, card in
                        let colors = [WidgetPalette.terracotta, WidgetPalette.amber, WidgetPalette.blue, WidgetPalette.mint]
                        let ink = isAccented ? primaryText : (index.isMultiple(of: 2) ? Color.white : WidgetPalette.lightInk)
                        Link(destination: card.deepLinkURL) {
                            VStack(alignment: .leading, spacing: isLarge ? 6 : 3) {
                                HStack(spacing: 5) {
                                    Image(systemName: card.icon)
                                        .font(.system(size: isLarge ? 12 : 10.5, weight: .bold))
                                        .foregroundStyle(ink)
                                    Text(card.title)
                                        .font(.system(size: isLarge ? 13.5 : 12, weight: .bold))
                                        .foregroundStyle(ink)
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                    Image(systemName: "arrow.up.right")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundStyle(ink)
                                }

                                let countText: String = {
                                    if card.openCount == 0 && card.errandCount == 0 { return "All clear" }
                                    let base = "\(card.openCount) item\(card.openCount == 1 ? "" : "s")"
                                    return card.errandCount > 0 ? "\(base) + \(card.errandCount) errand" : base
                                }()
                                Text(countText)
                                    .font(.system(size: isLarge ? 10.5 : 9.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(ink)
                                    .lineLimit(1)

                                if isLarge {
                                    if card.previewItems.isEmpty {
                                        Text("Tap to open list")
                                            .font(.caption2)
                                            .foregroundStyle(ink)
                                            .lineLimit(1)
                                    } else {
                                        VStack(alignment: .leading, spacing: 2) {
                                            ForEach(card.previewItems.prefix(3), id: \.self) { name in
                                                Text("• \(name)")
                                                    .font(.system(size: 11, weight: .medium))
                                                    .foregroundStyle(ink)
                                                    .lineLimit(1)
                                            }
                                        }
                                    }
                                    Spacer(minLength: 0)
                                } else if let first = card.previewItems.first {
                                    Text(first)
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundStyle(ink)
                                        .lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: isLarge ? 110 : 44, alignment: .topLeading)
                            .padding(.horizontal, 9)
                            .padding(.vertical, isLarge ? 9 : 6)
                            .background(RoundedRectangle(cornerRadius: 11).fill(isAccented ? rowFill : colors[index]))
                        }
                        .buttonStyle(.plain)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: - Components

    private func tabButton(id: String, label: String, count: Int?, active: Bool) -> some View {
        Button(intent: SwitchWidgetTabIntent(tab: id)) {
            HStack(spacing: 3) {
                Text(label)
                    .font(.system(size: 11, weight: active ? .bold : .semibold))
                if let count, count > 0 {
                    Text("\(count)")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .opacity(0.8)
                }
            }
            .foregroundStyle(active ? (isAccented ? primaryText : Color.white) : secondaryText)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
            .background(
                Capsule()
                    .fill(active ? (id == "life" && !isAccented ? WidgetPalette.blue : activeTabFill) : Color.primary.opacity(0.05))
                    .overlay(Capsule().strokeBorder(active ? activeTabBorder : rowBorder, lineWidth: active ? 1.0 : 0.7))
            )
        }
        .buttonStyle(.plain)
    }

    private func paginationFooter(tab: String, page: Int, totalPages: Int, leftLabel: String) -> some View {
        HStack(spacing: 6) {
            Text(leftLabel)
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(secondaryText)
                .lineLimit(1)
            Spacer(minLength: 4)
            if totalPages > 1 {
                HStack(spacing: 4) {
                    Button(intent: PageWidgetIntent(tab: tab, delta: -1, totalPages: totalPages)) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(primaryText)
                            .frame(width: 30, height: 22)
                            .contentShape(Rectangle())
                            .background(cardBackground(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)

                    Text("\(page + 1)/\(totalPages)")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(secondaryText)
                        .frame(minWidth: 24)

                    Button(intent: PageWidgetIntent(tab: tab, delta: 1, totalPages: totalPages)) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(primaryText)
                            .frame(width: 30, height: 22)
                            .contentShape(Rectangle())
                            .background(cardBackground(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func choreRow(_ row: WidgetChoreRow, compact: Bool) -> some View {
        let url = ChoreLockSharedConfig.verifyURL(choreId: row.id) ?? URL(string: "chorelock://verify/\(row.id)")!
        let subtitle: String = {
            if !row.proofStage.isEmpty { return row.proofStage }
            if row.minutesLate >= 15 { return formatLate(row.minutesLate) }
            if row.dueWithin24h { return "Due <24h" }
            if !row.dueTime.isEmpty { return row.dueTime }
            return row.durationMinutes > 0 ? "~\(row.durationMinutes)m" : ""
        }()
        return HStack(spacing: 5) {
            Link(destination: url) {
                HStack(spacing: 5) {
                    priorityIcon(row.priority)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(row.title)
                            .font(.system(size: compact ? 11 : 12.5, weight: .semibold))
                            .foregroundStyle(isAccented ? primaryText : Color.white)
                            .lineLimit(1)
                        if !compact && !subtitle.isEmpty {
                            Text(subtitle)
                                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(isAccented ? secondaryText : Color.white.opacity(0.9))
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !compact && row.minutesLate >= 15 {
                Button(intent: SnoozeTardyIntent(kind: "chore", itemId: row.id, preset: "1h")) {
                    actionChip(label: "1h", icon: "clock.arrow.circlepath", tint: WidgetPalette.amber)
                }
                .buttonStyle(.plain)
            }

            if row.requirePhoto {
                Link(destination: url) {
                    actionChip(label: compact ? nil : "Verify", icon: "camera.fill", tint: .white)
                }
                .buttonStyle(.plain)
            } else {
                Button(intent: CompleteChoreIntent(choreId: row.id, choreTitle: row.title, requirePhoto: false)) {
                    actionChip(label: compact ? nil : "Done", icon: "checkmark", tint: .white)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, compact ? 7 : 8)
        .padding(.vertical, compact ? 5 : 5.5)
        .background(RoundedRectangle(cornerRadius: 10).fill(isAccented ? rowFill : WidgetPalette.plum))
    }

    private func todoRow(_ row: WidgetTodoRow) -> some View {
        let url = openTabURL(for: "life")
        return HStack(spacing: 5) {
            Link(destination: url) {
                HStack(spacing: 5) {
                    priorityIcon(row.priority)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(row.title)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(primaryText)
                            .lineLimit(1)
                        let sub = row.minutesLate >= 15 ? formatLate(row.minutesLate) : (row.dueWithin24h && row.dueLabel.isEmpty ? "Due <24h" : row.dueLabel)
                        if !sub.isEmpty {
                            Text(sub)
                                .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(row.minutesLate >= 15 && !isAccented ? WidgetPalette.crimson : secondaryText)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if row.minutesLate >= 15 {
                Button(intent: SnoozeTardyIntent(kind: "todo", itemId: row.id, preset: "1h")) {
                    actionChip(label: "1h", icon: "clock.arrow.circlepath", tint: WidgetPalette.amber)
                }
                .buttonStyle(.plain)
            }

            Button(intent: ToggleTodoIntent(todoId: row.id, todoTitle: row.title)) {
                actionChip(label: "Done", icon: "checkmark", tint: WidgetPalette.sage)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5.5)
        .background(RoundedRectangle(cornerRadius: 10).fill(isAccented ? rowFill : WidgetPalette.mint))
    }

    private func cardBackground(cornerRadius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(rowFill)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(rowBorder, lineWidth: 0.75)
            )
    }

    private func scoreRing(score: Int, size: CGFloat, lineWidth: CGFloat) -> some View {
        let progress = CGFloat(min(100, max(0, score))) / 100.0
        let strokeColor: Color = isAccented
            ? .primary
            : (score >= 100 ? WidgetPalette.sage : WidgetPalette.terracotta)
        return ZStack {
            Circle().stroke(ringTrack, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.03, progress))
                .stroke(strokeColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(score)")
                .font(.system(size: size * 0.34, weight: .bold, design: .monospaced))
                .foregroundStyle(primaryText)
                .minimumScaleFactor(0.7)
        }
        .frame(width: size, height: size)
    }

    private func actionChip(label: String?, icon: String, tint: Color) -> some View {
        let fg: Color = isAccented ? .primary : tint
        let fill: Color = isAccented ? Color.primary.opacity(0.14) : tint.opacity(0.16)
        let border: Color = isAccented ? Color.primary.opacity(0.32) : tint.opacity(0.45)
        return HStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 9, weight: .bold))
            if let label {
                Text(label).font(.system(size: 9.5, weight: .bold))
            }
        }
        .foregroundStyle(fg)
        .padding(.horizontal, label == nil ? 6 : 7)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill(fill)
                .overlay(Capsule().strokeBorder(border, lineWidth: 0.9))
        )
    }

    private func badgePill(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .bold, design: .monospaced))
            .foregroundStyle(isAccented ? Color.primary : color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule()
                    .fill(isAccented ? Color.primary.opacity(0.14) : color.opacity(0.16))
                    .overlay(Capsule().strokeBorder(isAccented ? Color.primary.opacity(0.28) : color.opacity(0.35), lineWidth: 0.75))
            )
    }

    @ViewBuilder
    private func priorityIcon(_ priority: String) -> some View {
        switch priority.lowercased() {
        case "urgent":
            Image(systemName: "flame.fill")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(isAccented ? Color.primary : WidgetPalette.crimson)
        case "important":
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(isAccented ? Color.primary : WidgetPalette.amber)
        default:
            Circle()
                .fill(isAccented ? Color.primary.opacity(0.55) : WidgetPalette.sage)
                .frame(width: 6, height: 6)
        }
    }

    private func momentumGrid(days: [WidgetMomentumDot], columns: Int, dotSize: CGFloat, spacing: CGFloat) -> some View {
        let rows = (30 + columns - 1) / columns
        return VStack(alignment: .leading, spacing: spacing) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: spacing) {
                    ForEach(0..<columns, id: \.self) { col in
                        let idx = row * columns + col
                        if idx < 30 {
                            let status = idx < days.count ? days[idx].status : "empty"
                            momentumDot(status, size: dotSize)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func momentumDot(_ status: String, size: CGFloat) -> some View {
        let key = status.lowercased()
        if key == "full" {
            Circle().fill(isAccented ? Color.primary : WidgetPalette.terracotta).frame(width: size, height: size)
        } else if key == "partial" {
            Circle().fill(isAccented ? Color.primary.opacity(0.5) : WidgetPalette.sage.opacity(0.65)).frame(width: size, height: size)
        } else if key == "off_day" || key == "sick" {
            Circle().strokeBorder(isAccented ? Color.primary.opacity(0.75) : WidgetPalette.amber, lineWidth: 1.2).frame(width: size, height: size)
        } else {
            Circle().strokeBorder(isAccented ? Color.primary.opacity(0.24) : ringTrack, lineWidth: 1.0).frame(width: size, height: size)
        }
    }

    private func openTabURL(for tab: String) -> URL {
        switch tab.lowercased() {
        case "life": return ChoreLockSharedConfig.tabURL("life") ?? URL(string: "chorelock://tab/life")!
        case "shop": return ChoreLockSharedConfig.tabURL("shared") ?? URL(string: "chorelock://tab/shared")!
        default: return ChoreLockSharedConfig.tabURL("chores") ?? URL(string: "chorelock://tab/chores")!
        }
    }

    private func formatDots(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(value))" : String(format: "%.1f", value)
    }

    private func formatLate(_ mins: Int) -> String {
        if mins >= 60 { return "\(mins / 60)h \(mins % 60)m late" }
        return "\(mins)m late"
    }
}

struct ChoreLockWidget: Widget {
    var pinned: String? = nil
    var kind: String { pinned.map { "ChoreLockWidget." + $0 } ?? "ChoreLockWidget" }

    private var sizes: [WidgetFamily] {
        var result: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge]
        #if compiler(>=6.4)
        if #available(iOS 27.0, *) { result.append(.systemExtraLargePortrait) }
        #else
        if #available(iOS 27.0, *) {
            for raw in 0...32 {
                if let family = WidgetFamily(rawValue: raw),
                   family.description.lowercased().contains("portrait") {
                    result.append(family)
                    break
                }
            }
        }
        #endif
        return result
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ChoreLockProvider()) { entry in
            ChoreLockWidgetEntryView(entry: entry, pinned: pinned)
        }
        .configurationDisplayName(Text(pinned?.capitalized ?? "ChoreLock Hub"))
        .description("Shortest path to done, 5/10/20m picker, Chores, Life & 4 recent Shopping lists.")
        .supportedFamilies(pinned == nil ? sizes : sizes.filter { $0 != .systemSmall })
    }
}

// MARK: - Lock Screen Accessory Widgets (Inline / Circular / Rectangular)

struct ChoreLockLockScreenView: View {
    let entry: ChoreLockEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let s = entry.snapshot
        Group {
            if s.unavailable {
                Text("Open ChoreLock")
            } else {
            switch family {
            case .accessoryInline:
                if let active = s.activeTimer {
                    HStack(spacing: 4) {
                        Image(systemName: active.label == "Sweep" ? "timer" : "lock.fill")
                        Text(active.label)
                        Text(timerInterval: Date()...active.target, countsDown: true)
                    }
                } else if s.isActuallyFinished {
                    Label("All cleared · \(s.score100)/100", systemImage: "checkmark.seal.fill")
                } else if let top = s.chores.first {
                    Label("\(s.score100)/100 · \(top.title)", systemImage: top.priority == "urgent" ? "flame.fill" : "checklist")
                } else {
                    Label("\(s.score100)/100 · \(s.shortestPathSummary)", systemImage: "checklist")
                }

            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    Gauge(value: Double(min(100, max(0, s.score100))), in: 0...100) {
                        Image(systemName: "checklist")
                    } currentValueLabel: {
                        if let active = s.activeTimer {
                            Text(timerInterval: Date()...active.target, countsDown: true)
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .monospacedDigit()
                                .minimumScaleFactor(0.6)
                        } else {
                            Text("\(s.score100)")
                                .font(.system(size: 15, weight: .bold, design: .monospaced))
                        }
                    }
                    .gaugeStyle(.accessoryCircularCapacity)
                }

            default:
                VStack(alignment: .leading, spacing: 2) {
                    if let active = s.activeTimer {
                        HStack(spacing: 4) {
                            Image(systemName: "timer").font(.caption2.bold())
                            Text("\(active.label):")
                                .font(.caption2.weight(.bold))
                            Text(timerInterval: Date()...active.target, countsDown: true)
                                .font(.caption2.weight(.bold).monospacedDigit())
                        }
                    } else {
                        Text(s.isOffDay ? "Off Day · \(s.score100)/100" : "ChoreLock · \(s.score100)/100")
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                    }
                    Text(s.shortestPathSummary)
                        .font(.caption2.weight(.medium))
                        .lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        }
        .containerBackground(for: .widget) { Color.clear }
    }
}

struct ChoreLockLockScreenWidget: Widget {
    let kind: String = "ChoreLockLockScreenWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ChoreLockProvider()) { entry in
            ChoreLockLockScreenView(entry: entry)
        }
        .configurationDisplayName("ChoreLock Status")
        .description("Live countdown, shortest path, and daily score on your Lock Screen.")
        .supportedFamilies([.accessoryInline, .accessoryCircular, .accessoryRectangular])
    }
}
