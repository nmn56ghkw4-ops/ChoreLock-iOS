import Foundation

// Compact DTOs & snapshot builder for ChoreLockWidget (Home Screen, Lock Screen, Live Activities & Control Center).

struct WidgetStatus: Codable {
    // All status fields are optional. This sentinel is never rendered as a real day.
    static let empty = try! JSONDecoder().decode(WidgetStatus.self, from: Data("{}".utf8))

    let serverTime: String?
    let today: String?
    let enforcementTier: String?
    let presenceState: WidgetPresenceState?
    let unlock: WidgetUnlockDecision?
    let pacing: WidgetPacing?
    let frictionState: WidgetFrictionState?
    let frictionPrompt: WidgetFrictionPrompt?
    let offDayStatus: WidgetOffDayStatus?
    let kitchenCheck: WidgetKitchenCheck?
    let LocalValue09XDriftAlert: WidgetDriftAlert?
    let tardyItems: [WidgetTardyItem]?
    let score: WidgetScore?
    let momentum30: WidgetMomentum30?
    let chores: [WidgetChore]?
    let todos: [WidgetTodo]?
    let calendarEvents: [WidgetCalendarEvent]?
    let shoppingLists: [WidgetShoppingList]?

    enum CodingKeys: String, CodingKey {
        case today, score, chores, todos, unlock, pacing
        case serverTime = "server_time"
        case enforcementTier = "enforcement_tier"
        case presenceState = "presence_state"
        case frictionState = "friction_state"
        case frictionPrompt = "friction_prompt"
        case offDayStatus = "off_day_status"
        case kitchenCheck = "kitchen_check"
        case LocalValue09XDriftAlert = "LocalValue09X_drift_alert"
        case tardyItems = "tardy_items"
        case momentum30 = "momentum_30"
        case calendarEvents = "calendar_events"
        case shoppingLists = "shopping_lists"
    }
}

struct WidgetStatusEnvelope: Decodable {
    let status: WidgetStatus
}

struct WidgetPresenceState: Codable {
    let code: String?
    let label: String?
    let detail: String?
    let graceSecondsRemaining: Int?

    enum CodingKeys: String, CodingKey {
        case code, label, detail
        case graceSecondsRemaining = "grace_seconds_remaining"
    }
}

struct WidgetUnlockDecision: Codable {
    let unlocked: Bool?
    let phoneLocked: Bool?
    let requirementsMet: Bool?
    let requirementsRemaining: [String]?
    let overrideActive: Bool?
    let overrideUntil: String?
    let reason: String?

    enum CodingKeys: String, CodingKey {
        case unlocked, reason
        case phoneLocked = "phone_locked"
        case requirementsMet = "requirements_met"
        case requirementsRemaining = "requirements_remaining"
        case overrideActive = "override_active"
        case overrideUntil = "override_until"
    }
}

struct WidgetPacing: Codable {
    let lockAt: String?
    let countdownSeconds: Int?
    let headline: String?

    enum CodingKeys: String, CodingKey {
        case headline
        case lockAt = "lock_at"
        case countdownSeconds = "countdown_seconds"
    }
}

struct WidgetFrictionState: Codable {
    let tier: String?
    let cooldownUntil: String?
    let cooldownSeconds: Int?
    let passesToday: Int?
    let maxPassesBeforeCooldown: Int?

    enum CodingKeys: String, CodingKey {
        case tier
        case cooldownUntil = "cooldown_until"
        case cooldownSeconds = "cooldown_seconds"
        case passesToday = "passes_today"
        case maxPassesBeforeCooldown = "max_passes_before_cooldown"
    }
}

struct WidgetFrictionPrompt: Codable {
    let tier: String?
    let choreId: Int?
    let choreTitle: String?
    let mathQuestion: String?
    let mathAnswer: Int?
    let passesToday: Int?
    let maxPassesBeforeCooldown: Int?

    enum CodingKeys: String, CodingKey {
        case tier
        case choreId = "chore_id"
        case choreTitle = "chore_title"
        case mathQuestion = "math_question"
        case mathAnswer = "math_answer"
        case passesToday = "passes_today"
        case maxPassesBeforeCooldown = "max_passes_before_cooldown"
    }
}

struct WidgetOffDayStatus: Codable {
    let activeToday: Bool?
    let activeKind: String?
    let monthUsed: Int?
    let monthLimit: Int?
    let weekUsed: Int?
    let weekLimit: Int?
    let sickUsed60d: Int?
    let sickLimit60d: Int?
    let nextWorkingDay: String?

    enum CodingKeys: String, CodingKey {
        case activeToday = "active_today"
        case activeKind = "active_kind"
        case monthUsed = "month_used"
        case monthLimit = "month_limit"
        case weekUsed = "week_used"
        case weekLimit = "week_limit"
        case sickUsed60d = "sick_used_60d"
        case sickLimit60d = "sick_limit_60d"
        case nextWorkingDay = "next_working_day"
    }
}

struct WidgetKitchenCheck: Codable {
    let sinkOk: Bool?
    let dishwasherOk: Bool?
    let bothVerifiedOk: Bool?
    let nextPrompt: String?

    enum CodingKeys: String, CodingKey {
        case sinkOk = "sink_ok"
        case dishwasherOk = "dishwasher_ok"
        case bothVerifiedOk = "both_verified_ok"
        case nextPrompt = "next_prompt"
    }
}

struct WidgetDriftAlert: Codable {
    let active: Bool?
    let privateDriftWarning: Bool?
    let privateWarning: String?
    let summary: String?

    enum CodingKeys: String, CodingKey {
        case active, summary
        case privateDriftWarning = "private_drift_warning"
        case privateWarning = "private_warning"
    }
}

struct WidgetTardyItem: Codable, Hashable {
    let id: Int
    let kind: String
    let title: String
    let dueTime: String?
    let daysOverdue: Int?
    let minutesLate: Int?
    let isUrgent: Bool?
    let requirePhoto: Bool?

    enum CodingKeys: String, CodingKey {
        case id, kind, title
        case dueTime = "due_time"
        case daysOverdue = "days_overdue"
        case minutesLate = "minutes_late"
        case isUrgent = "is_urgent"
        case requirePhoto = "require_photo"
    }
}

struct WidgetScore: Codable {
    let requirementsMet: Bool?
    let dailyScore100: Int?
    let dailyPoints: Int?
    let dailyTarget: Int?
    let weeklyPoints: Int?
    let weeklyTarget: Int?
    let momentum30: WidgetMomentum30?
    let essentialsRemainingCount: Int?
    let sweepUntil: Int?
    let sweepMinutes: Int?
    let journalThisWeek: Int?
    let journalTargetWeek: Int?
    let journalRequiredTonight: Bool?
    let journalOverdueDate: String?
    let checkpointTime: String?

    enum CodingKeys: String, CodingKey {
        case requirementsMet = "requirements_met"
        case dailyScore100 = "daily_score_100"
        case dailyPoints = "daily_points"
        case dailyTarget = "daily_target"
        case weeklyPoints = "weekly_points"
        case weeklyTarget = "weekly_target"
        case momentum30 = "momentum_30"
        case essentialsRemainingCount = "essentials_remaining_count"
        case sweepUntil = "sweep_until"
        case sweepMinutes = "sweep_minutes"
        case journalThisWeek = "journal_this_week"
        case journalTargetWeek = "journal_target_week"
        case journalRequiredTonight = "journal_required_tonight"
        case journalOverdueDate = "journal_overdue_date"
        case checkpointTime = "checkpoint_time"
    }
}

struct WidgetMomentum30: Codable {
    let targetDots: Int?
    let earnedDots: Double?
    let rolling5dAvg: Int?
    let days: [WidgetMomentumDay]?

    enum CodingKeys: String, CodingKey {
        case days
        case targetDots = "target_dots"
        case earnedDots = "earned_dots"
        case rolling5dAvg = "rolling_5d_avg"
    }
}

struct WidgetMomentumDay: Codable, Identifiable, Hashable {
    var id: String { date ?? UUID().uuidString }
    let date: String?
    let score100: Int?
    let status: String?
    let dotValue: Double?

    enum CodingKeys: String, CodingKey {
        case date, status
        case score100 = "score_100"
        case dotValue = "dot_value"
    }
}

struct WidgetChore: Codable {
    let pushedToDate: String?
    let dueDate: String?
    let id: Int
    let title: String
    let dueToday: Bool?
    let completedToday: Bool?
    let requirePhoto: Bool?
    let requireBeforeAfter: Bool?
    let hasBeforePhoto: Bool?
    let beforeTakenAt: String?
    let minPhotoGapSeconds: Int?
    let priority: String?
    let isUrgent: Bool?
    let isMaintenance: Bool?
    let category: String?
    let scheduleType: String?
    let planKind: String?
    let offDayShifted: Bool?
    let dueTime: String?
    let dueWithin24h: Bool?
    let durationMinutes: Int?

    enum CodingKeys: String, CodingKey {
        case id, title, priority, category
        case pushedToDate = "pushed_to_date"
        case dueDate = "due_date"
        case dueToday = "due_today"
        case completedToday = "completed_today"
        case requirePhoto = "require_photo"
        case requireBeforeAfter = "require_before_after"
        case hasBeforePhoto = "has_before_photo"
        case beforeTakenAt = "before_taken_at"
        case minPhotoGapSeconds = "min_photo_gap_seconds"
        case isUrgent = "is_urgent"
        case isMaintenance = "is_maintenance"
        case scheduleType = "schedule_type"
        case planKind = "plan_kind"
        case offDayShifted = "off_day_shifted"
        case dueTime = "due_time"
        case dueWithin24h = "due_within_24h"
        case durationMinutes = "duration_minutes"
    }
}

struct WidgetTodo: Codable {
    let id: Int
    let title: String
    let done: Bool?
    let dueDate: String?
    let dueTime: String?
    let priority: String?
    let tier: String?
    let dueWithin24h: Bool?
    let needsTriage: Bool?
    let storeTag: String?

    enum CodingKeys: String, CodingKey {
        case id, title, done, priority, tier
        case dueDate = "due_date"
        case dueTime = "due_time"
        case dueWithin24h = "due_within_24h"
        case needsTriage = "needs_triage"
        case storeTag = "store_tag"
    }
}

struct WidgetAgendaItem: Codable, Hashable, Identifiable {
    let id: Int
    var source: String? = nil
    let day: String
    let title: String
    let time: String
}

struct WidgetCalendarEvent: Codable {
    let choreId: Int?
    let id: Int
    let title: String
    let startIso: String?
    let isAllDay: Bool?

    enum CodingKeys: String, CodingKey {
        case id, title
        case choreId = "chore_id"
        case startIso = "start_iso"
        case isAllDay = "is_all_day"
    }
}

struct WidgetShoppingList: Codable {
    let id: Int
    let name: String
    let isTemporary: Bool?
    let canonicalStore: String?
    let storeCategory: String?
    let combinedGroup: String?
    let createdAt: String?
    let lastActivityAt: String?
    let items: [WidgetShoppingItem]?

    enum CodingKeys: String, CodingKey {
        case id, name, items
        case isTemporary = "is_temporary"
        case canonicalStore = "canonical_store"
        case storeCategory = "store_category"
        case combinedGroup = "combined_group"
        case createdAt = "created_at"
        case lastActivityAt = "last_activity_at"
    }
}

struct WidgetShoppingItem: Codable, Identifiable {
    let id: Int
    let name: String
    let category: String?
    let aisle: String?
    let quantity: String?
    let checked: Bool?
    let storeHint: String?
    let assignedTo: String?
    let createdAt: String?
    let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id, name, category, aisle, quantity, checked
        case storeHint = "store_hint"
        case assignedTo = "assigned_to"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

struct WidgetMomentumDot: Codable, Identifiable, Hashable {
    let id: Int
    let status: String
    let score100: Int
}

struct WidgetChoreRow: Codable, Identifiable, Hashable {
    let id: Int
    let title: String
    let priority: String
    let requirePhoto: Bool
    let dueTime: String
    let dueWithin24h: Bool
    let isDaily: Bool
    let durationMinutes: Int
    let minutesLate: Int
    let proofStage: String
}

struct WidgetTodoRow: Codable, Identifiable, Hashable {
    let id: Int
    let title: String
    let priority: String
    let dueLabel: String
    let dueWithin24h: Bool
    let minutesLate: Int
    let storeTag: String
}

struct WidgetShopCard: Codable, Identifiable, Hashable {
    let id: String
    let listId: Int
    let categoryFilter: String?
    let title: String
    let icon: String
    let openCount: Int
    let errandCount: Int
    let previewItems: [String]
    let lastActivity: String

    var deepLinkURL: URL {
        ChoreLockSharedConfig.shoppingListURL(listId: listId, category: categoryFilter)
            ?? URL(string: "chorelock://tab/shared")!
    }
}

struct WidgetSnapshot: Codable, Hashable {
    let fetchedAt: Date
    let isStaleOffline: Bool
    let score100: Int
    let isOffDay: Bool
    let offDayMonthUsed: Int
    let offDayMonthLimit: Int
    let offDayWeekUsed: Int
    let offDayWeekLimit: Int
    let enforcementTier: String
    let presenceCode: String
    let presenceHeadline: String
    let lockAt: Date?
    let sweepEndsAt: Date?
    let sweepMinutes: Int
    let cooldownEndsAt: Date?
    let overrideEndsAt: Date?
    let beforeAfterReadyAt: Date?
    let beforeAfterChoreId: Int?
    let beforeAfterChoreTitle: String?
    let requirementsRemaining: [String]
    let kitchenPrompt: String
    let journalThisWeek: Int
    let journalTargetWeek: Int
    let journalRequiredTonight: Bool
    let driftWarning: String?
    let momentumDays: [WidgetMomentumDot]
    let earnedDots: Double
    let targetDots: Int
    let chores: [WidgetChoreRow]
    let totalOpenCount: Int
    let remainingEssentials: Int
    var requirementsMet = false
    var hasMomentum = false
    var hasJournalCount = false
    let lifeTodos: [WidgetTodoRow]
    var agenda: [WidgetAgendaItem] = []
    let nextEventLabel: String?
    let recentShopCards: [WidgetShopCard]
    let activeTab: String
    let choresPage: Int
    let lifePage: Int
    let selectedMinutes: Int
    let comboAltIndex: Int

    var activeTimer: (label: String, target: Date)? {
        let now = Date()
        if let s = sweepEndsAt, s > now { return ("Sweep", s) }
        if let b = beforeAfterReadyAt, b > now { return ("After photo", b) }
        if let c = cooldownEndsAt, c > now { return ("Cooldown", c) }
        if let l = lockAt, l > now, !requirementsRemaining.isEmpty { return ("Grace", l) }
        if let o = overrideEndsAt, o > now { return ("Override", o) }
        return nil
    }

    /// True ONLY when zero requirements, zero open chores, zero active sweep, and no required journal tonight remain.
    var isActuallyFinished: Bool {
        !unavailable && requirementsRemaining.isEmpty && (requirementsMet || chores.isEmpty) && kitchenPrompt.isEmpty && !journalRequiredTonight && sweepEndsAt == nil
    }

    var shortestPathSummary: String {
        if isActuallyFinished { return "Today is done" }
        if let driftWarning, !driftWarning.isEmpty { return driftWarning }
        if !kitchenPrompt.isEmpty { return kitchenPrompt }
        if let active = activeTimer {
            if active.label == "Sweep" { return "Clutter sweep running" }
            if active.label == "Cooldown" { return "20m cooldown · finish 1 chore to clear" }
            if active.label == "Grace" { return "Grace ticking · \(requirementsRemaining.first ?? "clear essentials")" }
        }

        if requirementsRemaining.isEmpty && journalRequiredTonight {
            return "Essentials cleared · Journal tonight (\(journalThisWeek)/\(journalTargetWeek))"
        }
        let essentialChores = chores.filter { $0.isDaily || $0.priority == "urgent" }
        let pathChores = essentialChores.isEmpty ? Array(chores.prefix(2)) : Array(essentialChores.prefix(2))
        let estMins = pathChores.reduce(0) { $0 + max(3, $1.durationMinutes > 0 ? $1.durationMinutes : 5) }
        let names = pathChores.map(\.title).joined(separator: " → ")
        if !names.isEmpty {
            let suffix = journalRequiredTonight ? " · +Journal" : ""
            return "Est. \(estMins)m · \(names)\(suffix)"
        }
        return "\(totalOpenCount) due today"
    }

    var weeklyForecastLine: String {
        if !hasJournalCount && !hasMomentum { return "Daily score · \(score100)/100" }
        if !hasMomentum { return "Journal · \(journalThisWeek)/\(journalTargetWeek) nights" }
        if !hasJournalCount { return "\(Int(earnedDots.rounded()))/\(targetDots) dots" }
        let remJournal = max(0, journalTargetWeek - journalThisWeek)
        let cal = Calendar.current
        let weekday = cal.component(.weekday, from: Date()) // 1=Sun, 2=Mon..7=Sat
        let nightsLeft = weekday == 1 ? 1 : (8 - weekday + 1)
        if remJournal > 0 && journalRequiredTonight {
            return "Journal tonight · \(remJournal) left (\(nightsLeft) night\(nightsLeft == 1 ? "" : "s") left)"
        }
        if remJournal > 0 {
            return "Journal \(journalThisWeek)/\(journalTargetWeek) · \(Int(earnedDots.rounded()))/\(targetDots) dots"
        }
        return "Journal on track · \(Int(earnedDots.rounded()))/\(targetDots) dots"
    }

    /// Selects a realistic chore combo fitting a 5 / 10 / 20 minute time budget (with alternate cycling).
    func timeBudgetCombo(minutes: Int, altIndex: Int) -> (items: [WidgetChoreRow], totalMinutes: Int, clearsEssential: Bool) {
        guard !isActuallyFinished, minutes > 0, !chores.isEmpty else { return ([], 0, false) }
        let pool = chores.filter { ($0.durationMinutes > 0 ? $0.durationMinutes : 5) <= minutes }
        let source = pool
        let offset = altIndex % max(1, source.count)
        let rotated = Array(source.dropFirst(offset) + source.prefix(offset))
        var chosen: [WidgetChoreRow] = []
        var used = 0
        for row in rotated {
            let dur = max(3, row.durationMinutes > 0 ? row.durationMinutes : 5)
            if used + dur <= minutes && chosen.count < 3 {
                chosen.append(row)
                used += dur
            }
        }
        return (chosen, used, !requirementsMet && chosen.contains { requirementsRemaining.contains($0.title) })
    }

    /// Computes upcoming exact deadline timestamps for deadline-driven WidgetKit timeline entries.
    func upcomingDeadlines(after now: Date) -> [Date] {
        var dates: [Date] = []
        let horizon = now.addingTimeInterval(6 * 3600)
        for d in [lockAt, sweepEndsAt, cooldownEndsAt, overrideEndsAt, beforeAfterReadyAt].compactMap({ $0 }) {
            if d > now.addingTimeInterval(15) && d <= horizon {
                dates.append(d)
            }
        }
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month, .day], from: now)
        for row in chores where !row.dueTime.isEmpty {
            let parts = row.dueTime.split(separator: ":")
            if parts.count >= 2, let h = Int(parts[0]), let m = Int(parts[1].prefix(2)) {
                var dc = comps; dc.hour = h; dc.minute = m; dc.second = 0
                if let dt = cal.date(from: dc), dt > now.addingTimeInterval(15), dt <= horizon {
                    dates.append(dt)
                }
            }
        }
        if journalRequiredTonight {
            var jc = comps; jc.hour = 20; jc.minute = 45; jc.second = 0
            if let dt = cal.date(from: jc), dt > now.addingTimeInterval(15), dt <= horizon {
                dates.append(dt)
            }
        }
        let unique = Array(Set(dates.map { Date(timeIntervalSince1970: floor($0.timeIntervalSince1970 / 60) * 60) }))
            .sorted()
        return Array(unique.prefix(6))
    }

    var offlineAgeLabel: String? {
        guard isStaleOffline else { return nil }
        let mins = max(1, Int(Date().timeIntervalSince(fetchedAt) / 60))
        if mins < 60 { return "Cached \(mins)m ago" }
        return "Cached \(mins / 60)h ago"
    }

    var unavailable: Bool { fetchedAt == .distantPast }

    static var placeholder: WidgetSnapshot {
        WidgetSnapshot(status: WidgetStatus.empty, isStaleOffline: true, fetchedAt: .distantPast)
    }

    init(
        status: WidgetStatus,
        isStaleOffline: Bool = false,
        fetchedAt: Date = Date(),
        activeTab: String = WidgetTabStorage.activeTab,
        choresPage: Int = WidgetTabStorage.choresPage,
        lifePage: Int = WidgetTabStorage.lifePage,
        selectedMinutes: Int = WidgetTabStorage.selectedMinutes,
        comboAltIndex: Int = WidgetTabStorage.comboAltIndex
    ) {
        self.fetchedAt = fetchedAt
        self.isStaleOffline = isStaleOffline
        self.activeTab = activeTab
        self.choresPage = choresPage
        self.lifePage = lifePage
        self.selectedMinutes = selectedMinutes
        self.comboAltIndex = comboAltIndex

        let now = Date()
        let rawScore = status.score?.dailyScore100 ?? status.score?.dailyPoints ?? 0
        score100 = min(100, max(0, rawScore))
        isOffDay = status.offDayStatus?.activeToday == true
            && !(status.offDayStatus?.activeKind ?? "").isEmpty
        offDayMonthUsed = status.offDayStatus?.monthUsed ?? 0
        offDayMonthLimit = status.offDayStatus?.monthLimit ?? 7
        offDayWeekUsed = status.offDayStatus?.weekUsed ?? 0
        offDayWeekLimit = status.offDayStatus?.weekLimit ?? 2
        enforcementTier = (status.enforcementTier ?? "OK").uppercased()
        presenceCode = (status.presenceState?.code ?? "cleared").lowercased()
        presenceHeadline = status.unlock?.reason ?? status.pacing?.headline ?? ""

        lockAt = ChoreLockSharedConfig.parseServerDate(status.pacing?.lockAt)
        let swEpoch = status.score?.sweepUntil ?? 0
        sweepEndsAt = swEpoch > Int(now.timeIntervalSince1970) ? Date(timeIntervalSince1970: TimeInterval(swEpoch)) : nil
        sweepMinutes = status.score?.sweepMinutes ?? 5
        cooldownEndsAt = ChoreLockSharedConfig.parseServerDate(status.frictionState?.cooldownUntil)
        overrideEndsAt = status.unlock?.overrideActive == true
            ? ChoreLockSharedConfig.parseServerDate(status.unlock?.overrideUntil)
            : nil

        requirementsMet = status.score?.requirementsMet == true
        requirementsRemaining = status.unlock?.requirementsRemaining ?? []
        journalThisWeek = status.score?.journalThisWeek ?? 0
        journalTargetWeek = status.score?.journalTargetWeek ?? 4
        journalRequiredTonight = status.score?.journalRequiredTonight == true
            || !(status.score?.journalOverdueDate ?? "").isEmpty

        if let kc = status.kitchenCheck, kc.bothVerifiedOk != true {
            if kc.sinkOk == true && kc.dishwasherOk != true {
                kitchenPrompt = "Kitchen: sink OK · snap dishwasher"
            } else if kc.dishwasherOk == true && kc.sinkOk != true {
                kitchenPrompt = "Kitchen: dishwasher OK · snap sink"
            } else {
                kitchenPrompt = ""
            }
        } else {
            kitchenPrompt = ""
        }

        if status.LocalValue09XDriftAlert?.privateDriftWarning == true,
           let w = status.LocalValue09XDriftAlert?.privateWarning, !w.isEmpty {
            driftWarning = w
        } else {
            driftWarning = nil
        }

        var baReady: Date? = nil
        var baId: Int? = nil
        var baTitle: String? = nil
        for ch in (status.chores ?? []) where (ch.dueToday ?? false) && !(ch.completedToday ?? false) && (ch.requireBeforeAfter ?? false) && (ch.hasBeforePhoto ?? false) {
            if let started = ChoreLockSharedConfig.parseServerDate(ch.beforeTakenAt) {
                let gap = TimeInterval(max(60, ch.minPhotoGapSeconds ?? 60))
                baReady = started.addingTimeInterval(gap)
                baId = ch.id
                baTitle = ch.title
                break
            }
        }
        beforeAfterReadyAt = baReady
        beforeAfterChoreId = baId
        beforeAfterChoreTitle = baTitle

        let mom = status.momentum30 ?? status.score?.momentum30
        let rawDays = mom?.days ?? []
        hasMomentum = !rawDays.isEmpty
        hasJournalCount = status.score?.journalThisWeek != nil
        momentumDays = rawDays.enumerated().map { idx, day in
            WidgetMomentumDot(id: idx, status: day.status ?? "miss", score100: day.score100 ?? 0)
        }
        earnedDots = mom?.earnedDots ?? Double(momentumDays.filter { $0.status == "full" }.count)
        targetDots = mom?.targetDots ?? 22

        var choreLateMap: [Int: Int] = [:]
        var todoLateMap: [Int: Int] = [:]
        for ti in (status.tardyItems ?? []) {
            if ti.kind == "chore" { choreLateMap[ti.id] = max(0, ti.minutesLate ?? 0) }
            else if ti.kind == "todo" { todoLateMap[ti.id] = max(0, ti.minutesLate ?? 0) }
        }

        let allChores = status.chores ?? []
        let eligible = allChores.filter { chore in
            (chore.dueToday ?? false)
                && !(chore.completedToday ?? false)
                && !(chore.isMaintenance ?? false)
                && (chore.planKind ?? "") != "journal"
                && (chore.planKind ?? "") != "sweep"
                && !(chore.offDayShifted ?? false)
        }
        let sortedChores = eligible.sorted { lhs, rhs in
            let lRank = WidgetSnapshot.priorityRank(lhs)
            let rRank = WidgetSnapshot.priorityRank(rhs)
            if lRank != rRank { return lRank < rRank }
            let lLate = choreLateMap[lhs.id] ?? 0
            let rLate = choreLateMap[rhs.id] ?? 0
            if lLate != rLate { return lLate > rLate }
            let lTime = lhs.dueTime ?? ""
            let rTime = rhs.dueTime ?? ""
            if lTime != rTime { return lTime < rTime }
            return lhs.id < rhs.id
        }
        totalOpenCount = sortedChores.count
        let kitchenPromptForRows = kitchenPrompt
        chores = sortedChores.map { chore in
            var stage = ""
            if (chore.requireBeforeAfter ?? false) && (chore.hasBeforePhoto ?? false) {
                stage = "Before saved · snap after"
            } else if chore.title.lowercased().contains("kitchen") && !kitchenPromptForRows.isEmpty {
                stage = kitchenPromptForRows
            }
            return WidgetChoreRow(
                id: chore.id,
                title: chore.title,
                priority: WidgetSnapshot.normalizedPriority(chore),
                requirePhoto: chore.requirePhoto ?? false,
                dueTime: chore.dueTime ?? "",
                dueWithin24h: chore.dueWithin24h ?? false,
                isDaily: (chore.category == "daily" || chore.scheduleType == "daily"),
                durationMinutes: chore.durationMinutes ?? 0,
                minutesLate: choreLateMap[chore.id] ?? 0,
                proofStage: stage
            )
        }

        if let remaining = status.score?.essentialsRemainingCount {
            remainingEssentials = max(0, remaining)
        } else {
            remainingEssentials = eligible.filter { ($0.category == "daily" || $0.scheduleType == "daily") }.count
        }

        let todayPrefix = String((status.today ?? "").prefix(10))
        let rawTodos = (status.todos ?? []).filter { !($0.done ?? false) && !($0.needsTriage ?? false) }
        let sortedTodos = rawTodos.sorted { lhs, rhs in
            let lr = WidgetSnapshot.todoPriorityRank(lhs)
            let rr = WidgetSnapshot.todoPriorityRank(rhs)
            if lr != rr { return lr < rr }
            let ld = (lhs.dueDate ?? "").isEmpty ? "9999-99-99" : String((lhs.dueDate ?? "").prefix(10))
            let rd = (rhs.dueDate ?? "").isEmpty ? "9999-99-99" : String((rhs.dueDate ?? "").prefix(10))
            if ld != rd { return ld < rd }
            return lhs.id < rhs.id
        }
        lifeTodos = sortedTodos.map { td in
            let prio = WidgetSnapshot.normalizedTodoPriority(td)
            let dd = String((td.dueDate ?? "").prefix(10))
            let label: String
            if dd.isEmpty {
                label = ""
            } else if !todayPrefix.isEmpty && dd == todayPrefix {
                label = (td.dueTime ?? "").isEmpty ? "Today" : "Today \(td.dueTime ?? "")"
            } else if !todayPrefix.isEmpty && dd < todayPrefix {
                label = "Overdue"
            } else {
                label = WidgetSnapshot.shortDate(dd)
            }
            return WidgetTodoRow(
                id: td.id,
                title: td.title,
                priority: prio,
                dueLabel: label,
                dueWithin24h: td.dueWithin24h ?? false,
                minutesLate: todoLateMap[td.id] ?? 0,
                storeTag: td.storeTag ?? ""
            )
        }

        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        let today = todayPrefix.isEmpty ? fmt.string(from: now) : todayPrefix
        let nextDay = Calendar.current.date(byAdding: .day, value: 1, to: fmt.date(from: today) ?? now) ?? now
        let tomorrow = fmt.string(from: nextDay)
        var dated: [(String, WidgetAgendaItem)] = []
        func dayLabel(_ day: String) -> String {
            day == today ? "Today" : (day == tomorrow ? "Tomorrow" : WidgetSnapshot.shortDate(day))
        }
        for todo in sortedTodos {
            let day = String((todo.dueDate ?? "").prefix(10))
            guard day.count == 10, day >= today else { continue }
            let time = todo.dueTime ?? ""
            dated.append(("0" + day + time, WidgetAgendaItem(id: -todo.id, source: "life", day: dayLabel(day), title: todo.title, time: time)))
        }
        for event in status.calendarEvents ?? [] {
            let start = event.startIso ?? ""
            var day = String(start.prefix(10))
            var source = "calendar"
            var time = event.isAllDay == true ? "" : String(start.dropFirst(11).prefix(5))
            if let id = event.choreId, id > 0, let chore = allChores.first(where: { $0.id == id }) {
                source = (chore.category == "daily" || chore.scheduleType == "daily") ? "daily" : "chore"
                if chore.completedToday == true && day == today { continue }
                let pushed = String((chore.pushedToDate ?? "").prefix(10))
                let due = String((chore.dueDate ?? "").prefix(10))
                if pushed >= today && day <= pushed { day = pushed }
                else if day == today && chore.dueToday == false && due > day { day = due }
                if let hour = chore.dueTime, !hour.isEmpty { time = hour }
            }
            guard day >= today, day.count == 10 else { continue }
            let label = dayLabel(day)
            if dated.contains(where: { $0.1.day == label && $0.1.title.caseInsensitiveCompare(event.title) == .orderedSame }) { continue }
            let item = WidgetAgendaItem(id: event.id, source: source, day: label, title: event.title, time: time)
            dated.append(((source == "daily" ? "1" : "0") + day + time, item))
        }
        let ordered = dated.sorted { $0.0 < $1.0 }.map { $0.1 }
        agenda = ordered
        nextEventLabel = ordered.first.map { "\($0.day) · \($0.title)" }


        // Top 4 most recently USED / UPDATED shopping lists as cards (including store-matched errand counts)
        let lists = status.shoppingLists ?? []
        let mainList = lists.first(where: { !($0.isTemporary ?? false) }) ?? lists.first
        var cards: [WidgetShopCard] = []

        func maxStamp(_ items: [WidgetShoppingItem], fallback: String) -> String {
            var best = ""
            for it in items {
                let u = it.updatedAt ?? ""
                let c = it.createdAt ?? ""
                let pick = u > c ? u : c
                if pick > best { best = pick }
            }
            return best.isEmpty ? fallback : best
        }

        func errandsForStore(_ storeName: String) -> Int {
            rawTodos.filter { td in
                WidgetStatusLoader.storeNamesMatch(td.storeTag ?? "", storeName)
                    || WidgetStatusLoader.storeNamesMatch(td.title, storeName)
            }.count
        }

        if let main = mainList {
            let allMainItems = main.items ?? []
            let foodItems = allMainItems.filter { ($0.category ?? "food") == "food" }
            let miscItems = allMainItems.filter { ($0.category ?? "food") != "food" }
            let fallback = main.lastActivityAt ?? main.createdAt ?? ""

            let openFood = foodItems.filter { !($0.checked ?? false) }
            cards.append(WidgetShopCard(
                id: "builtin-food-\(main.id)",
                listId: main.id,
                categoryFilter: "food",
                title: "Grocery",
                icon: "carrot.fill",
                openCount: openFood.count,
                errandCount: 0,
                previewItems: Array(openFood.prefix(3).map(\.name)),
                lastActivity: maxStamp(foodItems, fallback: fallback)
            ))

            let openMisc = miscItems.filter { !($0.checked ?? false) }
            cards.append(WidgetShopCard(
                id: "builtin-misc-\(main.id)",
                listId: main.id,
                categoryFilter: "household",
                title: "Misc.",
                icon: "shippingbox.fill",
                openCount: openMisc.count,
                errandCount: 0,
                previewItems: Array(openMisc.prefix(3).map(\.name)),
                lastActivity: maxStamp(miscItems, fallback: fallback)
            ))
        }

        for lst in lists where lst.id != mainList?.id {
            let items = lst.items ?? []
            let open = items.filter { !($0.checked ?? false) }
            let fallback = lst.lastActivityAt ?? lst.createdAt ?? ""
            let matchName = (lst.canonicalStore ?? "").isEmpty ? lst.name : (lst.canonicalStore ?? lst.name)
            cards.append(WidgetShopCard(
                id: "list-\(lst.id)",
                listId: lst.id,
                categoryFilter: nil,
                title: lst.name,
                icon: "bag.fill",
                openCount: open.count,
                errandCount: errandsForStore(matchName),
                previewItems: Array(open.prefix(3).map(\.name)),
                lastActivity: maxStamp(items, fallback: fallback)
            ))
        }

        cards.sort { lhs, rhs in
            if lhs.lastActivity != rhs.lastActivity { return lhs.lastActivity > rhs.lastActivity }
            if (lhs.openCount > 0) != (rhs.openCount > 0) { return lhs.openCount > rhs.openCount }
            return lhs.listId < rhs.listId
        }
        recentShopCards = Array(cards.prefix(4))
    }

    init(
        fetchedAt: Date,
        isStaleOffline: Bool,
        score100: Int,
        isOffDay: Bool,
        offDayMonthUsed: Int,
        offDayMonthLimit: Int,
        offDayWeekUsed: Int,
        offDayWeekLimit: Int,
        enforcementTier: String,
        presenceCode: String,
        presenceHeadline: String,
        lockAt: Date?,
        sweepEndsAt: Date?,
        sweepMinutes: Int,
        cooldownEndsAt: Date?,
        overrideEndsAt: Date?,
        beforeAfterReadyAt: Date?,
        beforeAfterChoreId: Int?,
        beforeAfterChoreTitle: String?,
        requirementsRemaining: [String],
        kitchenPrompt: String,
        journalThisWeek: Int,
        journalTargetWeek: Int,
        journalRequiredTonight: Bool,
        driftWarning: String?,
        momentumDays: [WidgetMomentumDot],
        earnedDots: Double,
        targetDots: Int,
        chores: [WidgetChoreRow],
        totalOpenCount: Int,
        remainingEssentials: Int,
        lifeTodos: [WidgetTodoRow],
        nextEventLabel: String?,
        recentShopCards: [WidgetShopCard],
        activeTab: String,
        choresPage: Int,
        lifePage: Int,
        selectedMinutes: Int,
        comboAltIndex: Int
    ) {
        self.fetchedAt = fetchedAt
        self.isStaleOffline = isStaleOffline
        self.score100 = score100
        self.isOffDay = isOffDay
        self.offDayMonthUsed = offDayMonthUsed
        self.offDayMonthLimit = offDayMonthLimit
        self.offDayWeekUsed = offDayWeekUsed
        self.offDayWeekLimit = offDayWeekLimit
        self.enforcementTier = enforcementTier
        self.presenceCode = presenceCode
        self.presenceHeadline = presenceHeadline
        self.lockAt = lockAt
        self.sweepEndsAt = sweepEndsAt
        self.sweepMinutes = sweepMinutes
        self.cooldownEndsAt = cooldownEndsAt
        self.overrideEndsAt = overrideEndsAt
        self.beforeAfterReadyAt = beforeAfterReadyAt
        self.beforeAfterChoreId = beforeAfterChoreId
        self.beforeAfterChoreTitle = beforeAfterChoreTitle
        self.requirementsRemaining = requirementsRemaining
        self.kitchenPrompt = kitchenPrompt
        self.journalThisWeek = journalThisWeek
        self.journalTargetWeek = journalTargetWeek
        self.journalRequiredTonight = journalRequiredTonight
        self.driftWarning = driftWarning
        self.momentumDays = momentumDays
        self.earnedDots = earnedDots
        self.targetDots = targetDots
        self.chores = chores
        self.totalOpenCount = totalOpenCount
        self.remainingEssentials = remainingEssentials
        self.lifeTodos = lifeTodos
        self.nextEventLabel = nextEventLabel
        self.recentShopCards = recentShopCards
        self.activeTab = activeTab
        self.choresPage = choresPage
        self.lifePage = lifePage
        self.selectedMinutes = selectedMinutes
        self.comboAltIndex = comboAltIndex
    }

    static func normalizedPriority(_ chore: WidgetChore) -> String {
        let raw = (chore.priority ?? ((chore.isUrgent ?? false) ? "urgent" : "normal")).lowercased()
        if raw == "urgent" || raw == "critical" { return "urgent" }
        if raw == "important" { return "important" }
        return "normal"
    }

    static func priorityRank(_ chore: WidgetChore) -> Int {
        switch normalizedPriority(chore) {
        case "urgent": return 0
        case "important": return 1
        default: return (chore.category == "daily" || chore.scheduleType == "daily") ? 2 : 3
        }
    }

    static func normalizedTodoPriority(_ todo: WidgetTodo) -> String {
        let raw = (todo.priority ?? todo.tier ?? "normal").lowercased()
        if raw == "urgent" || raw == "critical" { return "urgent" }
        if raw == "important" { return "important" }
        return "normal"
    }

    static func todoPriorityRank(_ todo: WidgetTodo) -> Int {
        switch normalizedTodoPriority(todo) {
        case "urgent": return 0
        case "important": return 1
        default: return (todo.dueWithin24h ?? false) ? 2 : 3
        }
    }

    static func shortDate(_ iso: String) -> String {
        let parts = iso.split(separator: "-")
        guard parts.count == 3, let m = Int(parts[1]), let d = Int(parts[2]) else { return iso }
        let months = ["", "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let mon = (m >= 1 && m < months.count) ? months[m] : "\(m)"
        return "\(mon) \(d)"
    }
}

enum WidgetStatusLoader {
    private static let cachedStatusKey = "chorelock_widget_last_status_json_v2"
    private static let cachedStatusDateKey = "chorelock_widget_last_status_date_v2"

    static func authorizedRequest(url: URL, method: String = "GET") -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 4
        req.setValue(ChoreLockSharedConfig.ownerToken, forHTTPHeaderField: "X-Owner-Token")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        return req
    }

    /// Fetches compact `/api/widget` first, falls back to `/api/status`, and caches the last good response on disk.
    static func fetchStatus() async -> WidgetStatus? {
        for path in ["/api/status", "/api/widget"] {
            guard let url = URL(string: "\(ChoreLockSharedConfig.serverBaseURL)\(path)") else { continue }
            let req = authorizedRequest(url: url)
            do {
                let (data, response) = try await URLSession.shared.data(for: req)
                guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else { continue }
                let normalized = try normalize(data)
                let decoded = try JSONDecoder().decode(WidgetStatus.self, from: normalized)
                guard decoded.score != nil, decoded.chores != nil else { continue }
                cacheStatusData(normalized)
                return decoded
            } catch {
                continue
            }
        }
        return nil
    }

    static func normalize(_ data: Data) throws -> Data {
        guard var root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              var todos = root["todos"] as? [[String: Any]] else { return data }
        for i in todos.indices {
            for key in ["needs_triage", "done", "due_within_24h"] {
                if let number = todos[i][key] as? NSNumber {
                    todos[i][key] = number.boolValue
                }
            }
        }
        root["todos"] = todos
        return try JSONSerialization.data(withJSONObject: root)
    }

    static func cacheStatusData(_ data: Data) {
        UserDefaults.standard.set(data, forKey: cachedStatusKey)
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: cachedStatusDateKey)
    }

    /// Loads the last real server snapshot instead of displaying fake placeholder chores when offline.
    static func loadCachedSnapshot() -> WidgetSnapshot? {
        guard let data = UserDefaults.standard.data(forKey: cachedStatusKey),
              let status = try? JSONDecoder().decode(WidgetStatus.self, from: data) else {
            return nil
        }
        let ts = UserDefaults.standard.double(forKey: cachedStatusDateKey)
        let fetched = ts > 0 ? Date(timeIntervalSince1970: ts) : Date()
        guard Calendar.current.isDateInToday(fetched) else { return nil }
        return WidgetSnapshot(status: status, isStaleOffline: Date().timeIntervalSince(fetched) > 30, fetchedAt: fetched)
    }

    /// Sends a POST mutation and decodes returned `{"status": ...}` directly to halve latency per widget tap.
    static func postMutation(path: String, body: [String: Any]) async -> (ok: Bool, status: WidgetStatus?) {
        guard let url = URL(string: "\(ChoreLockSharedConfig.serverBaseURL)\(path)") else { return (false, nil) }
        var req = authorizedRequest(url: url, method: "POST")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return (false, nil)
            }
            if let env = try? JSONDecoder().decode(WidgetStatusEnvelope.self, from: data) {
                if let encoded = try? JSONEncoder().encode(env.status) {
                    cacheStatusData(encoded)
                }
                return (true, env.status)
            }
            return (true, nil)
        } catch {
            return (false, nil)
        }
    }

    @discardableResult
    static func postJSON(path: String, body: [String: Any]) async -> Bool {
        let res = await postMutation(path: path, body: body)
        return res.ok
    }

    static func normalizeStore(_ raw: String) -> String {
        let base = raw.components(separatedBy: "(").first ?? raw
        return base.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    static func storeNamesMatch(_ a: String, _ b: String) -> Bool {
        let na = normalizeStore(a)
        let nb = normalizeStore(b)
        guard !na.isEmpty, !nb.isEmpty else { return false }
        return na == nb || na.contains(nb) || nb.contains(na)
    }

    static func openShoppingItems(for storeName: String, in status: WidgetStatus) -> [LiveShopRow] {
        let lists = status.shoppingLists ?? []
        var directListIds = Set<Int>()
        var combinedCategories = Set<String>()
        for list in lists where storeNamesMatch(list.name, storeName) || storeNamesMatch(list.canonicalStore ?? "", storeName) {
            directListIds.insert(list.id)
            if let cat = list.storeCategory, !cat.isEmpty { combinedCategories.insert(cat) }
        }
        if !combinedCategories.isEmpty {
            for list in lists {
                if let cat = list.storeCategory, combinedCategories.contains(cat), !(list.combinedGroup ?? "").isEmpty {
                    directListIds.insert(list.id)
                }
            }
        }

        var seen = Set<Int>()
        var rawItems: [WidgetShoppingItem] = []
        for list in lists where directListIds.contains(list.id) {
            for item in list.items ?? [] where !(item.checked ?? false) && !seen.contains(item.id) {
                seen.insert(item.id)
                rawItems.append(item)
            }
        }
        for list in lists {
            for item in list.items ?? [] where !(item.checked ?? false) && !seen.contains(item.id) {
                if storeNamesMatch(item.storeHint ?? "", storeName) {
                    seen.insert(item.id)
                    rawItems.append(item)
                }
            }
        }

        // Sort by aisle in walking order
        let sorted = rawItems.sorted { lhs, rhs in
            let la = (lhs.aisle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let ra = (rhs.aisle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if la.isEmpty != ra.isEmpty { return !la.isEmpty }
            let cmp = la.localizedStandardCompare(ra)
            if cmp != .orderedSame { return cmp == .orderedAscending }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        return sorted.map { item in
            LiveShopRow(
                id: item.id,
                name: item.name,
                checked: false,
                aisle: item.aisle ?? "",
                quantity: item.quantity ?? "",
                assignedTo: item.assignedTo ?? ""
            )
        }
    }

    static func openErrands(for storeName: String, in status: WidgetStatus) -> [LiveErrandRow] {
        (status.todos ?? [])
            .filter { !($0.done ?? false) && !($0.needsTriage ?? false) }
            .filter { td in
                storeNamesMatch(td.storeTag ?? "", storeName) || storeNamesMatch(td.title, storeName)
            }
            .prefix(3)
            .map { LiveErrandRow(id: $0.id, title: $0.title, done: false) }
    }
}
