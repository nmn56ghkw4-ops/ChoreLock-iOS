import ActivityKit
import Foundation

@MainActor
final class LiveActivityManager {
    static let shared = LiveActivityManager()

    private let storeDefaultsKey = "chorelock_live_store_name"
    private let dailyWindowSeconds: TimeInterval = 8 * 3600
    private let dailyRestartAfterSeconds: TimeInterval = 6 * 3600
    private var lastDailySignature: String = ""
    private var lastStoreSignature: String = ""

    private init() {}

    private func dailyContent(_ state: DailyChoresAttributes.ContentState) -> ActivityContent<DailyChoresAttributes.ContentState> {
        let cap = Date().addingTimeInterval(dailyWindowSeconds)
        let nextDeadline = state.activeTimer?.target
        let stale = nextDeadline.map { min($0, cap) } ?? cap
        return ActivityContent(state: state, staleDate: stale)
    }

    private func storeContent(_ state: StoreShoppingAttributes.ContentState) -> ActivityContent<StoreShoppingAttributes.ContentState> {
        ActivityContent(state: state, staleDate: Date().addingTimeInterval(dailyWindowSeconds))
    }

    // MARK: - Event-Driven & Shortest-Path Daily Live Activity

    func syncDailyActivity(from status: StatusResponse) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let now = Date()
        let score100 = min(100, max(0, status.score?.dailyScore100 ?? status.score?.dailyPoints ?? 0))
        let offDay = status.offDayStatus
        let isOffDay = offDay?.activeToday == true && !(offDay?.activeKind ?? "").isEmpty
        let tier = (status.enforcementTier ?? (status.entertainmentLocked ? "LOCKED" : "OK")).uppercased()

        let requirements = status.unlock?.requirementsRemaining
            ?? status.score?.requirementsRemaining
            ?? []
        let journalRequiredTonight = status.score?.journalRequiredTonight == true
            || !(status.score?.journalOverdueDate ?? "").isEmpty

        let kitchen = status.kitchenCheck
        let kitchenPrompt: String = {
            guard let k = kitchen, k.bothVerifiedOk != true else { return "" }
            if k.sinkOk == true && k.dishwasherOk != true {
                return "Kitchen: sink accepted · snap dishwasher"
            }
            if k.dishwasherOk == true && k.sinkOk != true {
                return "Kitchen: dishwasher OK · snap sink"
            }
            return ""
        }()

        // Ticking timers directly from server deadlines
        let lockAt = ChoreLockSharedConfig.parseServerDate(status.pacing.lockAt)
        let sweepUntilEpoch = status.score?.sweepUntil ?? 0
        let sweepEndsAt: Date? = sweepUntilEpoch > Int(now.timeIntervalSince1970)
            ? Date(timeIntervalSince1970: TimeInterval(sweepUntilEpoch))
            : nil
        let cooldownEndsAt = ChoreLockSharedConfig.parseServerDate(status.frictionState?.cooldownUntil)
        let overrideEndsAt = status.unlock?.overrideActive == true
            ? ChoreLockSharedConfig.parseServerDate(status.unlock?.overrideUntil)
            : nil

        // Before/after photo waiting window
        var beforeAfterReadyAt: Date? = nil
        var beforeAfterChoreId: Int? = nil
        var beforeAfterChoreTitle: String? = nil
        for ch in status.chores where ch.dueToday && !ch.completedToday && ch.requireBeforeAfter == true && ch.hasBeforePhoto == true {
            if let started = ChoreLockSharedConfig.parseServerDate(ch.beforeTakenAt) {
                let gap = TimeInterval(max(60, ch.minPhotoGapSeconds ?? 60))
                let ready = started.addingTimeInterval(gap)
                beforeAfterReadyAt = ready
                beforeAfterChoreId = ch.id
                beforeAfterChoreTitle = ch.title
                break
            }
        }

        // Tardy lookup for minutes-late badges
        var tardyById: [Int: Int] = [:]
        for t in (status.tardyItems ?? []) where t.kind == "chore" {
            tardyById[t.id] = max(0, t.minutesLate)
        }

        let candidates = status.chores.filter { chore in
            chore.dueToday
                && !chore.completedToday
                && !chore.isMaintenance
                && chore.planKind != "journal"
                && chore.planKind != "sweep"
                && chore.offDayShifted != true
        }

        let sorted = candidates.sorted { lhs, rhs in
            let lRank = priorityRank(lhs)
            let rRank = priorityRank(rhs)
            if lRank != rRank { return lRank < rRank }
            let lTime = lhs.dueTime ?? ""
            let rTime = rhs.dueTime ?? ""
            if lTime != rTime { return lTime < rTime }
            return lhs.id < rhs.id
        }

        let rows = sorted.prefix(4).map { chore -> LiveChoreRow in
            var stage = ""
            if chore.requireBeforeAfter == true && chore.hasBeforePhoto == true {
                stage = "Before saved · snap after photo"
            } else if chore.title.lowercased().contains("kitchen") && !kitchenPrompt.isEmpty {
                stage = kitchenPrompt
            }
            return LiveChoreRow(
                id: chore.id,
                title: chore.title,
                priority: chore.normalizedPriority,
                requirePhoto: chore.requirePhoto,
                dueTime: chore.dueTime ?? "",
                durationMinutes: chore.durationMinutes ?? 0,
                proofStage: stage,
                minutesLate: tardyById[chore.id] ?? 0
            )
        }

        let isTrulyComplete = requirements.isEmpty && rows.isEmpty && !journalRequiredTonight && sweepEndsAt == nil

        let headline: String
        if let active = sweepEndsAt, active > now {
            headline = "Clutter sweep in progress"
        } else if tier == "COOLDOWN_20M", let cd = cooldownEndsAt, cd > now {
            headline = "20m cooldown · finish 1 chore to clear"
        } else if tier == "FRICTION" {
            headline = "Friction active · finish an essential"
        } else if tier == "LOCKED" {
            headline = "Locked · \(requirements.first ?? "complete an essential")"
        } else if !kitchenPrompt.isEmpty {
            headline = kitchenPrompt
        } else if isOffDay {
            headline = requirements.isEmpty ? "Off Day · essentials clear" : "Off Day · \(requirements.count) essential left"
        } else if isTrulyComplete {
            headline = "All obligations cleared"
        } else if requirements.isEmpty && journalRequiredTonight {
            headline = "Essentials cleared · Journal tonight"
        } else {
            let mins = sorted.prefix(4).reduce(0) { $0 + max(3, $1.durationMinutes ?? 5) }
            headline = "\(sorted.count) left · ~\(mins)m"
        }

        // Deterministic math puzzle if in FRICTION tier
        var mathQ: String? = nil
        var mathA: Int? = nil
        var mathChoices: [Int] = []
        if tier == "FRICTION" {
            let bucket = Int(now.timeIntervalSince1970) / 300
            let a = 17 + (bucket % 29)
            let b = 14 + ((bucket * 7) % 23)
            mathQ = "\(a) + \(b)"
            mathA = a + b
            mathChoices = ChoreLockSharedConfig.mathChoices(for: a + b)
        }

        let state = DailyChoresAttributes.ContentState(
            score100: score100,
            isOffDay: isOffDay,
            headline: headline,
            items: Array(rows),
            updatedAt: now,
            lockAt: lockAt,
            sweepEndsAt: sweepEndsAt,
            cooldownEndsAt: cooldownEndsAt,
            overrideEndsAt: overrideEndsAt,
            beforeAfterReadyAt: beforeAfterReadyAt,
            beforeAfterChoreId: beforeAfterChoreId,
            beforeAfterChoreTitle: beforeAfterChoreTitle,
            tier: tier,
            requirementsRemaining: requirements,
            kitchenPrompt: kitchenPrompt,
            journalRequiredTonight: journalRequiredTonight,
            mathQuestion: mathQ,
            mathAnswer: mathA,
            mathChoices: mathChoices,
            frictionPassesToday: status.frictionState?.passesToday ?? 0,
            frictionMaxPasses: status.frictionState?.maxPassesBeforeCooldown ?? 2
        )

        let existing = Activity<DailyChoresAttributes>.activities

        if isTrulyComplete {
            lastDailySignature = ""
            if !existing.isEmpty {
                let finalContent = dailyContent(state)
                Task { @MainActor in
                    for activity in existing {
                        await activity.end(finalContent, dismissalPolicy: .immediate)
                    }
                }
            }
            return
        }

        let sig = state.changeSignature
        if let current = existing.first {
            let age = now.timeIntervalSince(current.attributes.startedAt)
            if age > dailyRestartAfterSeconds {
                lastDailySignature = sig
                let finalContent = dailyContent(state)
                Task { @MainActor in
                    for activity in existing {
                        await activity.end(finalContent, dismissalPolicy: .immediate)
                    }
                    let attributes = DailyChoresAttributes(startedAt: Date())
                    _ = try? Activity.request(
                        attributes: attributes,
                        content: self.dailyContent(state),
                        pushType: nil
                    )
                }
            } else if sig != lastDailySignature {
                lastDailySignature = sig
                Task { @MainActor in
                    await current.update(self.dailyContent(state))
                    for extra in existing.dropFirst() {
                        await extra.end(self.dailyContent(state), dismissalPolicy: .immediate)
                    }
                }
            }
        } else {
            lastDailySignature = sig
            Task { @MainActor in
                let attributes = DailyChoresAttributes(startedAt: Date())
                _ = try? Activity.request(
                    attributes: attributes,
                    content: self.dailyContent(state),
                    pushType: nil
                )
            }
        }
    }

    private func priorityRank(_ chore: Chore) -> Int {
        switch chore.normalizedPriority {
        case "urgent": return 0
        case "important": return 1
        default: return (chore.category == "daily" || chore.scheduleType == "daily") ? 2 : 3
        }
    }

    // MARK: - Contextual Store Shopping + Errands Live Activity (Aisle-Ordered)

    func startOrUpdateStoreActivity(
        storeName: String,
        items: [ShoppingItem],
        errands: [TodoItem] = [],
        lastCheckedItemId: Int? = nil,
        lastCheckedItemName: String? = nil
    ) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let trimmed = storeName.trimmingCharacters(in: .whitespacesAndNewlines)
        let unchecked = items.filter { !$0.checked }
        let openErrands = errands.filter { !$0.done }
        let existing = Activity<StoreShoppingAttributes>.activities

        if trimmed.isEmpty || (unchecked.isEmpty && openErrands.isEmpty) {
            endStoreActivity()
            return
        }

        UserDefaults.standard.set(trimmed, forKey: storeDefaultsKey)

        // Sort shopping items by aisle in walking order (aisle-assigned items first, grouped alphabetically/numerically)
        let aisleSorted = unchecked.sorted { lhs, rhs in
            let la = (lhs.aisle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let ra = (rhs.aisle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if la.isEmpty != ra.isEmpty { return !la.isEmpty }
            let cmp = la.localizedStandardCompare(ra)
            if cmp != .orderedSame { return cmp == .orderedAscending }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }

        let rows = aisleSorted.prefix(6).map { item in
            LiveShopRow(
                id: item.id,
                name: item.name,
                checked: item.checked,
                aisle: item.aisle ?? "",
                quantity: item.quantity ?? "",
                assignedTo: item.assignedTo ?? ""
            )
        }
        let errandRows = openErrands.prefix(3).map { td in
            LiveErrandRow(id: td.id, title: td.title, done: td.done)
        }
        let state = StoreShoppingAttributes.ContentState(
            storeName: trimmed,
            totalOpen: unchecked.count,
            items: Array(rows),
            errands: Array(errandRows),
            lastCheckedItemId: lastCheckedItemId,
            lastCheckedItemName: lastCheckedItemName,
            updatedAt: Date()
        )

        let matching = existing.first { activity in
            StoreMatcher.namesMatch(activity.content.state.storeName, trimmed)
        }
        let matchingId = matching?.id
        let sig = state.changeSignature

        if let matching, sig == lastStoreSignature, Date().timeIntervalSince(matching.attributes.startedAt) <= dailyRestartAfterSeconds {
            return
        }
        lastStoreSignature = sig

        Task { @MainActor in
            let content = self.storeContent(state)
            for other in existing where other.id != matchingId {
                await other.end(content, dismissalPolicy: .immediate)
            }
            if let matching {
                let age = Date().timeIntervalSince(matching.attributes.startedAt)
                if age > self.dailyRestartAfterSeconds {
                    await matching.end(content, dismissalPolicy: .immediate)
                    let attributes = StoreShoppingAttributes(startedAt: Date())
                    _ = try? Activity.request(attributes: attributes, content: content, pushType: nil)
                } else {
                    await matching.update(content)
                }
            } else {
                let attributes = StoreShoppingAttributes(startedAt: Date())
                _ = try? Activity.request(attributes: attributes, content: content, pushType: nil)
            }
        }
    }

    func syncStoreActivityIfActive(from status: StatusResponse) {
        let active = Activity<StoreShoppingAttributes>.activities
        guard let current = active.first else {
            UserDefaults.standard.removeObject(forKey: storeDefaultsKey)
            return
        }
        let storeName = current.content.state.storeName
        guard !storeName.isEmpty else { return }
        let match = StoreMatcher.match(storeName: storeName, in: status)
        if match.openItems.isEmpty && match.openTodos.isEmpty {
            endStoreActivity()
        } else {
            startOrUpdateStoreActivity(
                storeName: storeName,
                items: match.openItems,
                errands: match.openTodos,
                lastCheckedItemId: current.content.state.lastCheckedItemId,
                lastCheckedItemName: current.content.state.lastCheckedItemName
            )
        }
    }

    func endStoreActivity() {
        UserDefaults.standard.removeObject(forKey: storeDefaultsKey)
        lastStoreSignature = ""
        let existing = Activity<StoreShoppingAttributes>.activities
        guard !existing.isEmpty else { return }
        Task { @MainActor in
            for activity in existing {
                let finalState = StoreShoppingAttributes.ContentState(
                    storeName: activity.content.state.storeName,
                    totalOpen: 0,
                    items: [],
                    errands: [],
                    updatedAt: Date()
                )
                await activity.end(self.storeContent(finalState), dismissalPolicy: .immediate)
            }
        }
    }
}
