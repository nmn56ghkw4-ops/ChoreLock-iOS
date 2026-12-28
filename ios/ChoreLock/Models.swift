import Foundation

struct UnlockDecision: Codable {
    var unlocked: Bool
    var phoneLocked: Bool
    var pcLocked: Bool
    var requirementsMet: Bool
    var requirementsRemaining: [String]
    var overrideActive: Bool
    var overrideUntil: String
    var lockoutEnabled: Bool
    var enforcementMode: String
    var reason: String

    enum CodingKeys: String, CodingKey {
        case unlocked, reason
        case phoneLocked = "phone_locked"
        case pcLocked = "pc_locked"
        case requirementsMet = "requirements_met"
        case requirementsRemaining = "requirements_remaining"
        case overrideActive = "override_active"
        case overrideUntil = "override_until"
        case lockoutEnabled = "lockout_enabled"
        case enforcementMode = "enforcement_mode"
    }
}

struct PresenceStateInfo: Codable {
    var code: String
    var label: String
    var detail: String
    var proofAgeSeconds: Int? = nil
    var graceSecondsRemaining: Int? = nil
    var source: String? = nil
    var delayedUntil: String? = nil
    var delayUsedToday: Bool? = nil
    var canDelayUntil1pm: Bool? = nil
    var isManualHome: Bool? = nil

    enum CodingKeys: String, CodingKey {
        case code, label, detail
        case proofAgeSeconds = "proof_age_seconds"
        case graceSecondsRemaining = "grace_seconds_remaining"
        case source
        case delayedUntil = "delayed_until"
        case delayUsedToday = "delay_used_today"
        case canDelayUntil1pm = "can_delay_until_1pm"
        case isManualHome = "is_manual_home"
    }
}

struct AuditEvent: Codable, Identifiable {
    var id: Int
    var createdAt: String
    var category: String
    var actor: String
    var title: String
    var detail: String

    enum CodingKeys: String, CodingKey {
        case id, category, actor, title, detail
        case createdAt = "created_at"
    }
}

struct OffDayStatus: Codable, Sendable {
    var activeToday: Bool
    var activeKind: String
    var monthUsed: Int
    var monthLimit: Int
    var weekUsed: Int
    var weekLimit: Int
    var sickUsed60d: Int
    var sickLimit60d: Int
    var activeDates: [String]
    var nextWorkingDay: String

    init(
        activeToday: Bool = false,
        activeKind: String = "",
        monthUsed: Int = 0,
        monthLimit: Int = 7,
        weekUsed: Int = 0,
        weekLimit: Int = 2,
        sickUsed60d: Int = 0,
        sickLimit60d: Int = 2,
        activeDates: [String] = [],
        nextWorkingDay: String = ""
    ) {
        self.activeToday = activeToday
        self.activeKind = activeKind
        self.monthUsed = monthUsed
        self.monthLimit = monthLimit
        self.weekUsed = weekUsed
        self.weekLimit = weekLimit
        self.sickUsed60d = sickUsed60d
        self.sickLimit60d = sickLimit60d
        self.activeDates = activeDates
        self.nextWorkingDay = nextWorkingDay
    }

    enum CodingKeys: String, CodingKey {
        case activeToday = "active_today"
        case activeKind = "active_kind"
        case monthUsed = "month_used"
        case monthLimit = "month_limit"
        case weekUsed = "week_used"
        case weekLimit = "week_limit"
        case sickUsed60d = "sick_used_60d"
        case sickLimit60d = "sick_limit_60d"
        case activeDates = "active_dates"
        case nextWorkingDay = "next_working_day"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        activeToday = try c.decodeIfPresent(Bool.self, forKey: .activeToday) ?? false
        activeKind = try c.decodeIfPresent(String.self, forKey: .activeKind) ?? ""
        monthUsed = try c.decodeIfPresent(Int.self, forKey: .monthUsed) ?? 0
        monthLimit = try c.decodeIfPresent(Int.self, forKey: .monthLimit) ?? 7
        weekUsed = try c.decodeIfPresent(Int.self, forKey: .weekUsed) ?? 0
        weekLimit = try c.decodeIfPresent(Int.self, forKey: .weekLimit) ?? 2
        sickUsed60d = try c.decodeIfPresent(Int.self, forKey: .sickUsed60d) ?? 0
        sickLimit60d = try c.decodeIfPresent(Int.self, forKey: .sickLimit60d) ?? 2
        activeDates = try c.decodeIfPresent([String].self, forKey: .activeDates) ?? []
        nextWorkingDay = try c.decodeIfPresent(String.self, forKey: .nextWorkingDay) ?? ""
    }
}

struct MomentumDay: Codable, Identifiable, Hashable, Sendable {
    var id: String { date }
    var date: String
    var score100: Int
    var status: String
    var dotValue: Double

    init(date: String = "", score100: Int = 0, status: String = "miss", dotValue: Double = 0) {
        self.date = date
        self.score100 = score100
        self.status = status
        self.dotValue = dotValue
    }

    enum CodingKeys: String, CodingKey {
        case date, status
        case score100 = "score_100"
        case dotValue = "dot_value"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = try c.decodeIfPresent(String.self, forKey: .date) ?? ""
        score100 = try c.decodeIfPresent(Int.self, forKey: .score100) ?? 0
        status = try c.decodeIfPresent(String.self, forKey: .status) ?? "miss"
        dotValue = try c.decodeIfPresent(Double.self, forKey: .dotValue) ?? 0
    }
}

struct Momentum30: Codable, Sendable {
    var targetDots: Int
    var earnedDots: Double
    var rolling5dAvg: Int
    var days: [MomentumDay]

    init(targetDots: Int = 22, earnedDots: Double = 0, rolling5dAvg: Int = 0, days: [MomentumDay] = []) {
        self.targetDots = targetDots
        self.earnedDots = earnedDots
        self.rolling5dAvg = rolling5dAvg
        self.days = days
    }

    enum CodingKeys: String, CodingKey {
        case days
        case targetDots = "target_dots"
        case earnedDots = "earned_dots"
        case rolling5dAvg = "rolling_5d_avg"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        targetDots = try c.decodeIfPresent(Int.self, forKey: .targetDots) ?? 22
        earnedDots = try c.decodeIfPresent(Double.self, forKey: .earnedDots) ?? 0
        rolling5dAvg = try c.decodeIfPresent(Int.self, forKey: .rolling5dAvg) ?? 0
        days = try c.decodeIfPresent([MomentumDay].self, forKey: .days) ?? []
    }
}

struct FrictionState: Codable, Sendable {
    var tier: String
    var cooldownUntil: String
    var cooldownSeconds: Int
    var passesToday: Int
    var maxPassesBeforeCooldown: Int
    var cooldownActive: Bool

    init(
        tier: String = "OK",
        cooldownUntil: String = "",
        cooldownSeconds: Int = 0,
        passesToday: Int = 0,
        maxPassesBeforeCooldown: Int = 2,
        cooldownActive: Bool = false
    ) {
        self.tier = tier
        self.cooldownUntil = cooldownUntil
        self.cooldownSeconds = cooldownSeconds
        self.passesToday = passesToday
        self.maxPassesBeforeCooldown = maxPassesBeforeCooldown
        self.cooldownActive = cooldownActive
    }

    enum CodingKeys: String, CodingKey {
        case tier
        case cooldownUntil = "cooldown_until"
        case cooldownSeconds = "cooldown_seconds"
        case passesToday = "passes_today"
        case maxPassesBeforeCooldown = "max_passes_before_cooldown"
        case cooldownActive = "cooldown_active"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        tier = try c.decodeIfPresent(String.self, forKey: .tier) ?? "OK"
        cooldownUntil = try c.decodeIfPresent(String.self, forKey: .cooldownUntil) ?? ""
        cooldownSeconds = try c.decodeIfPresent(Int.self, forKey: .cooldownSeconds) ?? 0
        passesToday = try c.decodeIfPresent(Int.self, forKey: .passesToday) ?? 0
        maxPassesBeforeCooldown = try c.decodeIfPresent(Int.self, forKey: .maxPassesBeforeCooldown) ?? 2
        cooldownActive = try c.decodeIfPresent(Bool.self, forKey: .cooldownActive) ?? (cooldownSeconds > 0)
    }
}

struct FrictionPromptResponse: Codable, Sendable {
    var tier: String
    var choreId: Int?
    var choreTitle: String?
    var dueTime: String?
    var dailyScore100: Int?
    var mathQuestion: String
    var mathAnswer: Int
    var passesToday: Int
    var maxPassesBeforeCooldown: Int
    var cooldownSeconds: Int

    init(
        tier: String = "OK",
        choreId: Int? = nil,
        choreTitle: String? = nil,
        dueTime: String? = nil,
        dailyScore100: Int? = nil,
        mathQuestion: String = "",
        mathAnswer: Int = 0,
        passesToday: Int = 0,
        maxPassesBeforeCooldown: Int = 2,
        cooldownSeconds: Int = 0
    ) {
        self.tier = tier
        self.choreId = choreId
        self.choreTitle = choreTitle
        self.dueTime = dueTime
        self.dailyScore100 = dailyScore100
        self.mathQuestion = mathQuestion
        self.mathAnswer = mathAnswer
        self.passesToday = passesToday
        self.maxPassesBeforeCooldown = maxPassesBeforeCooldown
        self.cooldownSeconds = cooldownSeconds
    }

    enum CodingKeys: String, CodingKey {
        case tier
        case choreId = "chore_id"
        case choreTitle = "chore_title"
        case dueTime = "due_time"
        case dailyScore100 = "daily_score_100"
        case mathQuestion = "math_question"
        case mathAnswer = "math_answer"
        case passesToday = "passes_today"
        case maxPassesBeforeCooldown = "max_passes_before_cooldown"
        case cooldownSeconds = "cooldown_seconds"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        tier = try c.decodeIfPresent(String.self, forKey: .tier) ?? "OK"
        choreId = try c.decodeIfPresent(Int.self, forKey: .choreId)
        choreTitle = try c.decodeIfPresent(String.self, forKey: .choreTitle)
        dueTime = try c.decodeIfPresent(String.self, forKey: .dueTime)
        dailyScore100 = try c.decodeIfPresent(Int.self, forKey: .dailyScore100)
        mathQuestion = try c.decodeIfPresent(String.self, forKey: .mathQuestion) ?? ""
        mathAnswer = try c.decodeIfPresent(Int.self, forKey: .mathAnswer) ?? 0
        passesToday = try c.decodeIfPresent(Int.self, forKey: .passesToday) ?? 0
        maxPassesBeforeCooldown = try c.decodeIfPresent(Int.self, forKey: .maxPassesBeforeCooldown) ?? 2
        cooldownSeconds = try c.decodeIfPresent(Int.self, forKey: .cooldownSeconds) ?? 0
    }
}

struct StatusResponse: Codable {
    var serverTime: String
    var today: String
    var stage: Int
    var loudAlarm: Bool
    var phoneLocked: Bool? = nil
    var pcLocked: Bool
    var entertainmentLocked: Bool
    var lockoutEnabled: Bool
    var unlock: UnlockDecision? = nil
    var hasGeminiKey: Bool
    var inconsolableMessage: String
    var homeResetTip: String
    var score: ScoreInfo?
    var kitchenCheck: KitchenCheckInfo?
    var accentTheme: String?
    var appearanceMode: String?
    var pacing: PacingInfo
    var reschedulePattern: ReschedulePattern?
    var contacts: ContactsInfo
    var chores: [Chore]
    var tardyItems: [TardyItem]? = nil
    var isAtHome: Bool? = nil
    var weekProjections: [WeekProjectionDay]? = nil
    var weekdayLoads: [String: Int]? = nil
    var suggestedWeekPreview: [SuggestedWeekItem]? = nil
    var maintenanceDue: [Chore]? = nil
    var shoppingLists: [ShoppingList]
    var shoppingStaples: [ShoppingStaple]? = nil
    var combineSuggestions: [CombineSuggestion]?
    var archivedLists: [ArchivedList]?
    var triage: TriageBundle?
    var locations: [SavedLocation]
    var todos: [TodoItem]?
    var LocalValue09XTasks: [LocalValue08XTask]?
    var recipes: [Recipe]?
    var documents: [SharedDocument]?
    var calendarEvents: [SharedCalendarEvent]?
    var reminderRevision: Int? = nil
    var reminders: [ServerReminder]? = nil
    var locationReminders: [ServerLocationReminder]? = nil
    var recentNotifications: [OwnerNotification]?
    var finances: FinancesBundle?
    var journal: JournalBundle
    var presenceState: PresenceStateInfo? = nil
    var auditEvents: [AuditEvent]? = nil
    var offDayStatus: OffDayStatus? = nil
    var momentum30: Momentum30? = nil
    var enforcementTier: String? = nil
    var frictionState: FrictionState? = nil

    var effectiveMomentum30: Momentum30? {
        momentum30 ?? score?.momentum30
    }

    var effectiveFrictionState: FrictionState? {
        frictionState ?? score?.frictionState
    }

    var isPhoneLocked: Bool {
        unlock?.phoneLocked ?? phoneLocked ?? entertainmentLocked
    }

    var isRequirementsMet: Bool {
        unlock?.requirementsMet ?? score?.requirementsMet ?? score?.checkpointCleared ?? false
    }

    var remainingUnlockItems: [String] {
        unlock?.requirementsRemaining ?? score?.requirementsRemaining ?? []
    }

    enum CodingKeys: String, CodingKey {
        case serverTime = "server_time"
        case today, stage, pacing, contacts, chores, locations, journal, triage, todos, recipes, documents, finances, unlock
        case tardyItems = "tardy_items"
        case isAtHome = "is_at_home"
        case reschedulePattern = "reschedule_pattern"
        case calendarEvents = "calendar_events"
        case reminderRevision = "reminder_revision"
        case reminders
        case locationReminders = "location_reminders"
        case LocalValue09XTasks = "LocalValue09X_tasks"
        case recentNotifications = "recent_notifications"
        case loudAlarm = "loud_alarm"
        case phoneLocked = "phone_locked"
        case pcLocked = "pc_locked"
        case entertainmentLocked = "entertainment_locked"
        case lockoutEnabled = "lockout_enabled"
        case hasGeminiKey = "has_gemini_key"
        case inconsolableMessage = "inconsolable_message"
        case homeResetTip = "home_reset_tip"
        case score
        case kitchenCheck = "kitchen_check"
        case accentTheme = "accent_theme"
        case appearanceMode = "appearance_mode"
        case weekProjections = "week_projections"
        case weekdayLoads = "weekday_loads"
        case suggestedWeekPreview = "suggested_week_preview"
        case maintenanceDue = "maintenance_due"
        case shoppingLists = "shopping_lists"
        case shoppingStaples = "shopping_staples"
        case combineSuggestions = "combine_suggestions"
        case archivedLists = "archived_lists"
        case presenceState = "presence_state"
        case auditEvents = "audit_events"
        case offDayStatus = "off_day_status"
        case momentum30 = "momentum_30"
        case enforcementTier = "enforcement_tier"
        case frictionState = "friction_state"
    }
}

struct ScoreInfo: Codable {
    var dailyPoints: Int
    var dailyTarget: Int
    var dailyMax: Int
    var checkpointPoints: Int
    var checkpointTime: String
    var checkpointCleared: Bool
    var requirementsMet: Bool? = nil
    var requirementsRemaining: [String]? = nil
    var isWeekend: Bool
    var weeklyPoints: Int
    var weeklyTarget: Int
    var weeklyMax: Int
    var weeklyAnchorPoints: Int
    var weeklyPoolPoints: Int
    var weeklyPoolDone: Int
    var weeklyPoolTotal: Int
    var weekKey: String
    var weekStart: String
    var weekEnd: String
    var maintenanceDoneThisWeek: Int
    var maintenanceTotalThisWeek: Int
    var journalThisWeek: Int?
    var journalTargetWeek: Int?
    var journalMinWeek: Int?
    var journalBonus: Int? = nil
    var journalRequiredTonight: Bool? = nil
    var journalOverdueDate: String? = nil
    var journalOverdueDates: [String]? = nil
    var weeklyPassed: Bool? = nil
    var sweepUntil: Int? = nil
    var sweepMinutes: Int? = nil
    var assignedWeeklyMax: Int? = nil
    var sortingWeeklyPotential: Int? = nil
    var journalLastWeek: Int?
    var journalPenaltyPoints: Int?
    var journalCarryoverLockActive: Bool?
    var dailyScore100: Int? = nil
    var momentum30: Momentum30? = nil
    var enforcementTier: String? = nil
    var frictionState: FrictionState? = nil
    var essentialsRemainingCount: Int? = nil

    enum CodingKeys: String, CodingKey {
        case dailyPoints = "daily_points"
        case dailyTarget = "daily_target"
        case dailyMax = "daily_max"
        case checkpointPoints = "checkpoint_points"
        case checkpointTime = "checkpoint_time"
        case checkpointCleared = "checkpoint_cleared"
        case requirementsMet = "requirements_met"
        case requirementsRemaining = "requirements_remaining"
        case isWeekend = "is_weekend"
        case weeklyPoints = "weekly_points"
        case weeklyTarget = "weekly_target"
        case weeklyMax = "weekly_max"
        case weeklyAnchorPoints = "weekly_anchor_points"
        case weeklyPoolPoints = "weekly_pool_points"
        case weeklyPoolDone = "weekly_pool_done"
        case weeklyPoolTotal = "weekly_pool_total"
        case weekKey = "week_key"
        case weekStart = "week_start"
        case weekEnd = "week_end"
        case maintenanceDoneThisWeek = "maintenance_done_this_week"
        case maintenanceTotalThisWeek = "maintenance_total_this_week"
        case journalThisWeek = "journal_this_week"
        case journalTargetWeek = "journal_target_week"
        case journalMinWeek = "journal_min_week"
        case journalBonus = "journal_bonus"
        case journalRequiredTonight = "journal_required_tonight"
        case journalOverdueDate = "journal_overdue_date"
        case journalOverdueDates = "journal_overdue_dates"
        case weeklyPassed = "weekly_passed"
        case sweepUntil = "sweep_until"
        case sweepMinutes = "sweep_minutes"
        case assignedWeeklyMax = "assigned_weekly_max"
        case sortingWeeklyPotential = "sorting_weekly_potential"
        case journalLastWeek = "journal_last_week"
        case journalPenaltyPoints = "journal_penalty_points"
        case journalCarryoverLockActive = "journal_carryover_lock_active"
        case dailyScore100 = "daily_score_100"
        case momentum30 = "momentum_30"
        case enforcementTier = "enforcement_tier"
        case frictionState = "friction_state"
        case essentialsRemainingCount = "essentials_remaining_count"
    }
}

struct KitchenCheckInfo: Codable {
    var explanation: String? = nil
    var sinkState: String
    var sinkSource: String? = nil
    var sinkUpdatedAt: String? = nil
    var sinkSummary: String? = nil
    var sinkOk: Bool? = nil
    var dishwasherState: String
    var dishwasherSource: String? = nil
    var dishwasherUpdatedAt: String? = nil
    var dishwasherSummary: String? = nil
    var dishwasherOk: Bool? = nil
    var updatedAt: String
    var checkedToday: Bool
    var bothChecked: Bool? = nil
    var bothVerifiedOk: Bool? = nil
    var missingView: String? = nil
    var nextPrompt: String? = nil

    enum CodingKeys: String, CodingKey {
        case explanation
        case sinkState = "sink_state"
        case sinkSource = "sink_source"
        case sinkUpdatedAt = "sink_updated_at"
        case sinkSummary = "sink_summary"
        case sinkOk = "sink_ok"
        case dishwasherState = "dishwasher_state"
        case dishwasherSource = "dishwasher_source"
        case dishwasherUpdatedAt = "dishwasher_updated_at"
        case dishwasherSummary = "dishwasher_summary"
        case dishwasherOk = "dishwasher_ok"
        case updatedAt = "updated_at"
        case checkedToday = "checked_today"
        case bothChecked = "both_checked"
        case bothVerifiedOk = "both_verified_ok"
        case missingView = "missing_view"
        case nextPrompt = "next_prompt"
    }
}

struct ReschedulePattern: Codable {
    let chronicAlert: Bool
    let consecutiveHeavyDays: Int
    let movesLast3Days: Int
    let movesLast7Days: Int
    let summary: String

    enum CodingKeys: String, CodingKey {
        case summary
        case chronicAlert = "chronic_alert"
        case consecutiveHeavyDays = "consecutive_heavy_days"
        case movesLast3Days = "moves_last_3_days"
        case movesLast7Days = "moves_last_7_days"
    }
}

struct ChoreSubtask: Codable, Identifiable {
    let id: Int
    let title: String
    var doneToday: Bool
    var points: Int?

    enum CodingKeys: String, CodingKey {
        case id, title, points
        case doneToday = "done_today"
    }
}

struct OwnerNotification: Codable, Identifiable {
    let id: Int
    let title: String
    let body: String
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, title, body
        case createdAt = "created_at"
    }
}

struct LocalValue08XTask: Codable, Identifiable {
    let id: Int
    var title: String
    var notes: String
    var dueDate: String
    var done: Bool
    var isUrgent: Bool
    var addedBy: String
    var createdAt: String?

    enum CodingKeys: String, CodingKey {
        case id, title, notes, done
        case dueDate = "due_date"
        case isUrgent = "is_urgent"
        case addedBy = "added_by"
        case createdAt = "created_at"
    }
}

struct PacingInfo: Codable {
    var stage: Int
    var checkedIn: Bool
    var checkedInAt: String
    var leftHomeAt: String? = nil
    var lockAt: String? = nil
    var homeWiFiConfirmed: Bool? = nil
    var countdownSeconds: Int? = nil
    var lockedByArrival: Bool? = nil
    var choreStartAt: String?
    var targetFinishTime: String
    var lowEnergy: Bool
    var lowEnergySatisfied: Bool
    var lowEnergyUsedThisWeek: Int
    var lowEnergyLimit: Int
    var reschedulesUsedThisWeek: Int?
    var reschedulesLimit: Int?
    var slotMinutes: Int
    var nextDeadline: String
    var remainingCount: Int
    var doneCount: Int
    var photoVerifiedToday: Bool
    var canSnooze: Bool?
    var slackMinutes: Int?
    var maxStartDelayMinutes: Int?
    var snoozeCount: Int?
    var arrivalCheckNeeded: Bool?
    var arrivalSinkChecked: Bool?
    var arrivalDishwasherChecked: Bool?
    var arrivalStartTimerNeeded: Bool?
    var headline: String

    enum CodingKeys: String, CodingKey {
        case stage, headline
        case checkedIn = "checked_in"
        case checkedInAt = "checked_in_at"
        case leftHomeAt = "left_home_at"
        case lockAt = "lock_at"
        case homeWiFiConfirmed = "home_wifi_confirmed"
        case countdownSeconds = "countdown_seconds"
        case lockedByArrival = "locked_by_arrival"
        case choreStartAt = "chore_start_at"
        case targetFinishTime = "target_finish_time"
        case lowEnergy = "low_energy"
        case lowEnergySatisfied = "low_energy_satisfied"
        case lowEnergyUsedThisWeek = "low_energy_used_this_week"
        case lowEnergyLimit = "low_energy_limit"
        case reschedulesUsedThisWeek = "reschedules_used_this_week"
        case reschedulesLimit = "reschedules_limit"
        case slotMinutes = "slot_minutes"
        case nextDeadline = "next_deadline"
        case remainingCount = "remaining_count"
        case doneCount = "done_count"
        case photoVerifiedToday = "photo_verified_today"
        case canSnooze = "can_snooze"
        case slackMinutes = "slack_minutes"
        case maxStartDelayMinutes = "max_start_delay_minutes"
        case snoozeCount = "snooze_count"
        case arrivalCheckNeeded = "arrival_check_needed"
        case arrivalSinkChecked = "arrival_sink_checked"
        case arrivalDishwasherChecked = "arrival_dishwasher_checked"
        case arrivalStartTimerNeeded = "arrival_start_timer_needed"
    }
}

struct ContactsInfo: Codable {
    let LocalValue09XFacetime: String
    let ownerFacetime: String
    let ownerName: String

    enum CodingKeys: String, CodingKey {
        case LocalValue09XFacetime = "LocalValue09X_facetime"
        case ownerFacetime = "owner_facetime"
        case ownerName = "owner_name"
    }
}

struct Chore: Codable, Identifiable {
    let id: Int
    let title: String
    let description: String
    let section: String?
    let category: String?
    let points: Int?
    let scheduleType: String
    let scheduleDays: String?
    let onceDate: String?
    let dateMode: String?
    let scheduledDate: String?
    var plannedDate: String? = nil
    var planKind: String? = nil
    var dueTime: String? = nil
    var timeSlot: String? = nil
    var durationMinutes: Int? = nil
    var dueThisWeek: Bool? = nil
    var sweepMinutes: Int? = nil
    let intervalDays: Int
    var flexDays: Int? = nil
    var effort: String? = nil
    let pushedToDate: String?
    var note: String?
    var daysOverdue: Int?
    let nextDueDate: String?
    let needsBaseline: Bool?
    let requirePhoto: Bool
    var cameraHint: String? = nil
    let requireBeforeAfter: Bool?
    var hasBeforePhoto: Bool?
    var beforeTakenAt: String?
    let minPhotoGapSeconds: Int?
    let maxPhotoGapSeconds: Int?
    let compareHistory: Bool
    let isMaintenance: Bool
    let needsTriage: Bool?
    var isUrgent: Bool?
    var dueToday: Bool
    var completedToday: Bool
    let doneLast7Days: Int
    let lastCompletedDate: String?
    var lastCompletedAt: String? = nil
    var daysSinceDone: Int? = nil
    var completion: CompletionInfo?
    var lastAttempt: VerificationAttempt?
    var subtasks: [ChoreSubtask]?
    var subtaskPointsEarned: Int?
    var earnedPointsToday: Int?
    var priority: String? = nil
    var dueWithin24h: Bool? = nil
    var offDayShifted: Bool? = nil
    var shiftedTo: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, title, description, section, category, points, completion, subtasks, priority
        case subtaskPointsEarned = "subtask_points_earned"
        case earnedPointsToday = "earned_points_today"
        case scheduleType = "schedule_type"
        case scheduleDays = "schedule_days"
        case onceDate = "once_date"
        case dateMode = "date_mode"
        case scheduledDate = "scheduled_date"
        case plannedDate = "planned_date"
        case planKind = "plan_kind"
        case dueTime = "due_time"
        case timeSlot = "time_slot"
        case durationMinutes = "duration_minutes"
        case dueThisWeek = "due_this_week"
        case sweepMinutes = "sweep_minutes"
        case intervalDays = "interval_days"
        case flexDays = "flex_days"
        case effort
        case pushedToDate = "pushed_to_date"
        case note
        case daysOverdue = "days_overdue"
        case nextDueDate = "next_due_date"
        case needsBaseline = "needs_baseline"
        case requirePhoto = "require_photo"
        case cameraHint = "camera_hint"
        case requireBeforeAfter = "require_before_after"
        case hasBeforePhoto = "has_before_photo"
        case beforeTakenAt = "before_taken_at"
        case minPhotoGapSeconds = "min_photo_gap_seconds"
        case maxPhotoGapSeconds = "max_photo_gap_seconds"
        case compareHistory = "compare_history"
        case isMaintenance = "is_maintenance"
        case needsTriage = "needs_triage"
        case isUrgent = "is_urgent"
        case dueToday = "due_today"
        case completedToday = "completed_today"
        case doneLast7Days = "done_last_7_days"
        case lastCompletedDate = "last_completed_date"
        case lastCompletedAt = "last_completed_at"
        case daysSinceDone = "days_since_done"
        case lastAttempt = "last_attempt"
        case dueWithin24h = "due_within_24h"
        case offDayShifted = "off_day_shifted"
        case shiftedTo = "shifted_to"
    }
}

extension Chore {
    var normalizedPriority: String {
        let raw = (priority ?? (isUrgent == true ? "urgent" : "normal")).lowercased()
        if raw == "urgent" || raw == "critical" { return "urgent" }
        if raw == "important" || raw == "high" { return "important" }
        return "normal"
    }

    var isDailyNonMaintenanceEssential: Bool {
        !isMaintenance && (category == "daily" || scheduleType == "daily")
    }
}

struct TardyItem: Codable, Identifiable, Equatable {
    let id: Int
    let kind: String
    let title: String
    var dueTime: String? = nil
    var dueDate: String? = nil
    var daysOverdue: Int = 0
    var minutesLate: Int = 0
    var isUrgent: Bool = false
    var isMaintenance: Bool = false
    var requirePhoto: Bool = false
    var planKind: String? = nil

    var uniqueKey: String { "\(kind)-\(id)" }

    enum CodingKeys: String, CodingKey {
        case id, kind, title
        case dueTime = "due_time"
        case dueDate = "due_date"
        case daysOverdue = "days_overdue"
        case minutesLate = "minutes_late"
        case isUrgent = "is_urgent"
        case isMaintenance = "is_maintenance"
        case requirePhoto = "require_photo"
        case planKind = "plan_kind"
    }
}

struct CompletionInfo: Codable {
    let completedAt: String
    let verifiedByGemini: Int
    let geminiReason: String
    var verificationSource: String? = nil

    enum CodingKeys: String, CodingKey {
        case completedAt = "completed_at"
        case verifiedByGemini = "verified_by_gemini"
        case geminiReason = "gemini_reason"
        case verificationSource = "verification_source"
    }
}

struct VerificationAttempt: Codable {
    var id: Int? = nil
    let passed: Int
    let reason: String
    let roast: String
    let hasPhoto: Bool?
    var verdictStatus: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, passed, reason, roast
        case hasPhoto = "has_photo"
        case verdictStatus = "verdict_status"
    }
}

struct CombineSuggestion: Codable, Identifiable {
    var id: String { "\(category)-\(listIds.map(String.init).joined(separator: "-"))" }
    let category: String
    let groupName: String
    let listIds: [Int]
    let existingName: String
    let newName: String
    let prompt: String

    enum CodingKeys: String, CodingKey {
        case category, prompt
        case groupName = "group_name"
        case listIds = "list_ids"
        case existingName = "existing_name"
        case newName = "new_name"
    }
}

struct ShoppingList: Codable, Identifiable {
    let id: Int
    var name: String
    let isTemporary: Bool
    let autoClear: Bool
    var canonicalStore: String?
    var storeCategory: String?
    var combinedGroup: String?
    var items: [ShoppingItem]

    enum CodingKeys: String, CodingKey {
        case id, name, items
        case isTemporary = "is_temporary"
        case autoClear = "auto_clear"
        case canonicalStore = "canonical_store"
        case storeCategory = "store_category"
        case combinedGroup = "combined_group"
    }
}

struct ShoppingItem: Codable, Identifiable {
    let id: Int
    let listId: Int
    let name: String
    let category: String
    let aisle: String?
    var checked: Bool
    let addedBy: String
    var originListId: Int?
    var originStore: String?
    var quantity: String? = nil
    var note: String? = nil
    var storeHint: String? = nil
    var assignedTo: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, name, category, aisle, checked, quantity, note
        case listId = "list_id"
        case addedBy = "added_by"
        case originListId = "origin_list_id"
        case originStore = "origin_store"
        case storeHint = "store_hint"
        case assignedTo = "assigned_to"
    }
}

struct ShoppingStaple: Codable, Identifiable {
    let id: Int
    let name: String
    let aisle: String?
    let category: String?
    let quantity: String?
    let storeHint: String?
    let useCount: Int?

    enum CodingKeys: String, CodingKey {
        case id, name, aisle, category, quantity
        case storeHint = "store_hint"
        case useCount = "use_count"
    }
}

struct SavedLocation: Codable, Identifiable {
    let id: Int
    let name: String
    let address: String
    let latitude: Double
    let longitude: Double
    let radiusMeters: Double
    let triggerType: String

    enum CodingKeys: String, CodingKey {
        case id, name, address, latitude, longitude
        case radiusMeters = "radius_meters"
        case triggerType = "trigger_type"
    }
}

struct JournalBundle: Codable {
    var today: JournalEntry
    let promptTime: String
    var dueNow: Bool
    var requiredTonight: Bool? = nil
    var overdueDate: String? = nil
    var overdueDates: [String]? = nil
    let history: [JournalHistoryItem]

    enum CodingKeys: String, CodingKey {
        case today, history
        case promptTime = "prompt_time"
        case dueNow = "due_now"
        case requiredTonight = "required_tonight"
        case overdueDate = "overdue_date"
        case overdueDates = "overdue_dates"
    }
}

struct JournalEntry: Codable {
    let date: String
    let mood: Int
    let content: String
    let wordCount: Int

    enum CodingKeys: String, CodingKey {
        case date, mood, content
        case wordCount = "word_count"
    }
}

struct JournalHistoryItem: Codable, Identifiable {
    var id: String { date }
    let date: String
    let mood: Int
    let wordCount: Int
    var content: String? = nil

    enum CodingKeys: String, CodingKey {
        case date, mood, content
        case wordCount = "word_count"
    }
}

struct StatusWrapper: Codable {
    let status: StatusResponse
}

struct PhotoVerifyResponse: Codable {
    let passed: Bool
    var attemptId: Int? = nil
    let verdict: GeminiVerdict
    var status: StatusResponse? = nil
    var advisory: Bool? = nil

    enum CodingKeys: String, CodingKey {
        case passed, verdict, status, advisory
        case attemptId = "attempt_id"
    }
}

struct GeminiVerdict: Codable {
    var status: String? = nil
    let completed: Bool
    let confidence: Double
    let reason: String
    let roast: String

    enum CodingKeys: String, CodingKey {
        case status, completed, confidence, reason, roast
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        status = try container.decodeIfPresent(String.self, forKey: .status)
        completed = try container.decodeIfPresent(Bool.self, forKey: .completed) ?? false
        confidence = try container.decodeIfPresent(Double.self, forKey: .confidence) ?? 0.9
        reason = try container.decode(String.self, forKey: .reason)
        roast = try container.decodeIfPresent(String.self, forKey: .roast) ?? ""
    }
}

struct LowEnergyReasonResponse: Codable {
    let verdict: LowEnergyVerdict
    let status: StatusResponse
}

struct ArchivedList: Codable, Identifiable {
    let id: Int
    let name: String
    let archivedAt: String
    let items: [ArchivedItem]

    enum CodingKeys: String, CodingKey {
        case id, name, items
        case archivedAt = "archived_at"
    }
}

struct ArchivedItem: Codable {
    let name: String
}

struct TriageBundle: Codable {
    let chores: [Chore]
    var todos: [TodoItem]? = nil
    let items: [ShoppingItem]
}

struct WeekProjectionDay: Codable, Identifiable {
    var id: String { date }
    let date: String
    let weekday: Int
    let dayName: String
    let isToday: Bool
    let extrasCount: Int
    let chores: [ProjectedChore]
    let todos: [ProjectedTodo]

    enum CodingKeys: String, CodingKey {
        case date, weekday, chores, todos
        case dayName = "day_name"
        case isToday = "is_today"
        case extrasCount = "extras_count"
    }
}

struct ProjectedChore: Codable, Identifiable {
    let id: Int
    let title: String
    let planKind: String
    let category: String
    let isMaintenance: Bool
    let requirePhoto: Bool
    let points: Int
    let dueTime: String
    let timeSlot: String
    let dueDate: String
    let nextDueDate: String
    let plannedDate: String
    let completedToday: Bool
    let sweepMinutes: Int
    var lastCompletedAt: String? = nil
    var daysSinceDone: Int? = nil

    enum CodingKeys: String, CodingKey {
        case id, title, category, points
        case planKind = "plan_kind"
        case isMaintenance = "is_maintenance"
        case requirePhoto = "require_photo"
        case dueTime = "due_time"
        case timeSlot = "time_slot"
        case dueDate = "due_date"
        case nextDueDate = "next_due_date"
        case plannedDate = "planned_date"
        case completedToday = "completed_today"
        case sweepMinutes = "sweep_minutes"
        case lastCompletedAt = "last_completed_at"
        case daysSinceDone = "days_since_done"
    }
}

struct ProjectedTodo: Codable, Identifiable {
    let id: Int
    let title: String
    let notes: String
    let dueDate: String
    let dueTime: String
    let timeSlot: String
    let done: Bool
    let sharedWithLocalValue08X: Bool
    let priority: String

    enum CodingKeys: String, CodingKey {
        case id, title, notes, done, priority
        case dueDate = "due_date"
        case dueTime = "due_time"
        case timeSlot = "time_slot"
        case sharedWithLocalValue08X = "shared_with_LocalValue09X"
    }
}

struct SuggestedWeekItem: Codable, Identifiable {
    var id: Int
    let kind: String
    let title: String
    let mode: String
    let slot: String
    let note: String
    var days: [Int]? = nil
    var day: String? = nil
    var intervalDays: Int? = nil

    enum CodingKeys: String, CodingKey {
        case id, kind, title, mode, slot, note, days, day
        case intervalDays = "interval_days"
    }
}

struct TodoSubtask: Codable, Identifiable {
    let id: Int
    let todoId: Int
    let title: String
    var done: Bool

    enum CodingKeys: String, CodingKey {
        case id, title, done
        case todoId = "todo_id"
    }
}

struct TodoItem: Codable, Identifiable {
    let id: Int
    let title: String
    let notes: String
    let dueDate: String
    var tier: String?
    var dateMode: String?
    var dueTime: String?
    var priority: String?
    var dueAt: String?
    var storeTag: String?
    var durationMinutes: Int? = nil
    var sharedWithLocalValue08X: Bool? = nil
    var subtasks: [TodoSubtask]? = nil
    var completedAt: String? = nil
    var dueWithin24h: Bool? = nil
    var done: Bool

    enum CodingKeys: String, CodingKey {
        case id, title, notes, done, tier, priority, subtasks
        case dueWithin24h = "due_within_24h"
        case dueDate = "due_date"
        case dateMode = "date_mode"
        case dueTime = "due_time"
        case dueAt = "due_at"
        case storeTag = "store_tag"
        case durationMinutes = "duration_minutes"
        case sharedWithLocalValue08X = "shared_with_LocalValue09X"
        case completedAt = "completed_at"
    }
}

struct Recipe: Codable, Identifiable {
    let id: Int
    let title: String
    let sourceUrl: String
    let servings: String
    let prepTime: String
    let ingredients: [String]
    let steps: [String]

    enum CodingKeys: String, CodingKey {
        case id, title, servings, ingredients, steps
        case sourceUrl = "source_url"
        case prepTime = "prep_time"
    }
}

struct SharedDocument: Codable, Identifiable {
    let id: Int
    let title: String
    let filename: String
    let mimeType: String
    let sizeBytes: Int
    let sharedWithLocalValue08X: Bool
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, title, filename
        case mimeType = "mime_type"
        case sizeBytes = "size_bytes"
        case sharedWithLocalValue08X = "shared_with_LocalValue09X"
        case createdAt = "created_at"
    }
}

struct SharedCalendarEvent: Codable, Identifiable {
    let id: Int
    var title: String
    var startIso: String
    var endIso: String
    var isAllDay: Bool
    var location: String
    var notes: String
    var isHoliday: Bool
    var addedBy: String

    enum CodingKeys: String, CodingKey {
        case id, title, location, notes
        case startIso = "start_iso"
        case endIso = "end_iso"
        case isAllDay = "is_all_day"
        case isHoliday = "is_holiday"
        case addedBy = "added_by"
    }
}

struct FinancesBundle: Codable {
    let month: String
    let monthIncome: Double
    let monthExpense: Double
    let monthNet: Double
    let transactions: [FinanceTx]

    enum CodingKeys: String, CodingKey {
        case month, transactions
        case monthIncome = "month_income"
        case monthExpense = "month_expense"
        case monthNet = "month_net"
    }
}

struct FinanceTx: Codable, Identifiable {
    let id: Int
    let txType: String
    let amount: Double
    let merchant: String
    let category: String
    let account: String
    let txDate: String
    let notes: String

    enum CodingKeys: String, CodingKey {
        case id, amount, merchant, category, account, notes
        case txType = "tx_type"
        case txDate = "tx_date"
    }
}

struct LowEnergyVerdict: Codable {
    let approved: Bool
    let reply: String
    let suggestedPhoto: String

    enum CodingKeys: String, CodingKey {
        case approved, reply
        case suggestedPhoto = "suggested_photo"
    }
}
