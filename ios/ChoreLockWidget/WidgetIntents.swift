import ActivityKit
import AppIntents
import Foundation
import WidgetKit

/// Persists interactive widget UI state inside the widget extension's own container (no App Groups needed).
enum WidgetTabStorage {
    private static let tabKey = "chorelock_widget_active_tab_v1"
    private static let choresPageKey = "chorelock_widget_chores_page_v1"
    private static let lifePageKey = "chorelock_widget_life_page_v1"
    private static let minutesKey = "chorelock_widget_time_budget_v1"
    private static let altIndexKey = "chorelock_widget_combo_alt_v1"

    static var activeTab: String {
        get {
            let v = (UserDefaults.standard.string(forKey: tabKey) ?? "chores").lowercased()
            return ["chores", "life", "shop"].contains(v) ? v : "chores"
        }
        set { UserDefaults.standard.set(newValue.lowercased(), forKey: tabKey) }
    }

    static var choresPage: Int {
        get { max(0, UserDefaults.standard.integer(forKey: choresPageKey)) }
        set { UserDefaults.standard.set(max(0, newValue), forKey: choresPageKey) }
    }

    static var lifePage: Int {
        get { max(0, UserDefaults.standard.integer(forKey: lifePageKey)) }
        set { UserDefaults.standard.set(max(0, newValue), forKey: lifePageKey) }
    }

    static var selectedMinutes: Int {
        get { UserDefaults.standard.integer(forKey: minutesKey) }
        set { UserDefaults.standard.set(max(0, newValue), forKey: minutesKey) }
    }

    static var comboAltIndex: Int {
        get { max(0, UserDefaults.standard.integer(forKey: altIndexKey)) }
        set { UserDefaults.standard.set(max(0, newValue), forKey: altIndexKey) }
    }
}

enum WidgetLiveActivityUpdater {
    static func updateDaily(from status: WidgetStatus) async {
        let snapshot = WidgetSnapshot(status: status)
        let activities = Activity<DailyChoresAttributes>.activities
        guard !activities.isEmpty else { return }
        let rows = snapshot.chores.prefix(4).map { row in
            LiveChoreRow(
                id: row.id,
                title: row.title,
                priority: row.priority,
                requirePhoto: row.requirePhoto,
                dueTime: row.dueTime,
                durationMinutes: row.durationMinutes,
                proofStage: row.proofStage,
                minutesLate: row.minutesLate
            )
        }
        var mathQ: String? = status.frictionPrompt?.mathQuestion
        var mathA: Int? = status.frictionPrompt?.mathAnswer
        var choices: [Int] = []
        if snapshot.enforcementTier == "FRICTION", let a = mathA {
            choices = ChoreLockSharedConfig.mathChoices(for: a)
        } else {
            mathQ = nil; mathA = nil
        }

        let state = DailyChoresAttributes.ContentState(
            score100: snapshot.score100,
            isOffDay: snapshot.isOffDay,
            headline: snapshot.shortestPathSummary,
            items: Array(rows),
            updatedAt: Date(),
            lockAt: snapshot.lockAt,
            sweepEndsAt: snapshot.sweepEndsAt,
            cooldownEndsAt: snapshot.cooldownEndsAt,
            overrideEndsAt: snapshot.overrideEndsAt,
            beforeAfterReadyAt: snapshot.beforeAfterReadyAt,
            beforeAfterChoreId: snapshot.beforeAfterChoreId,
            beforeAfterChoreTitle: snapshot.beforeAfterChoreTitle,
            tier: snapshot.enforcementTier,
            requirementsRemaining: snapshot.requirementsRemaining,
            kitchenPrompt: snapshot.kitchenPrompt,
            journalRequiredTonight: snapshot.journalRequiredTonight,
            mathQuestion: mathQ,
            mathAnswer: mathA,
            mathChoices: choices,
            frictionPassesToday: status.frictionState?.passesToday ?? 0,
            frictionMaxPasses: status.frictionState?.maxPassesBeforeCooldown ?? 2
        )
        let cap = Date().addingTimeInterval(8 * 3600)
        let stale = state.activeTimer.map { min($0.target, cap) } ?? cap
        let content = ActivityContent(state: state, staleDate: stale)
        for activity in activities {
            if snapshot.isActuallyFinished {
                await activity.end(content, dismissalPolicy: .immediate)
            } else {
                await activity.update(content)
            }
        }
    }

    static func updateStore(
        storeName: String,
        from status: WidgetStatus,
        lastCheckedItemId: Int? = nil,
        lastCheckedItemName: String? = nil
    ) async {
        let activities = Activity<StoreShoppingAttributes>.activities
        guard !activities.isEmpty else { return }
        let rows = WidgetStatusLoader.openShoppingItems(for: storeName, in: status)
        let errands = WidgetStatusLoader.openErrands(for: storeName, in: status)
        let state = StoreShoppingAttributes.ContentState(
            storeName: storeName,
            totalOpen: rows.count,
            items: Array(rows.prefix(6)),
            errands: errands,
            lastCheckedItemId: lastCheckedItemId,
            lastCheckedItemName: lastCheckedItemName,
            updatedAt: Date()
        )
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(8 * 3600))
        for activity in activities where WidgetStatusLoader.storeNamesMatch(activity.content.state.storeName, storeName) {
            if rows.isEmpty && errands.isEmpty {
                await activity.end(content, dismissalPolicy: .immediate)
            } else {
                await activity.update(content)
            }
        }
    }
}

extension WidgetTabStorage {
    static func takeNavigationRefresh() -> Bool {
        let defaults = UserDefaults.standard
        return Date().timeIntervalSince1970 - defaults.double(forKey: "widgetNavigationTime") < 3
    }
}

// MARK: - Navigation & Selection Intents

struct SwitchWidgetTabIntent: AppIntent {
    static var title: LocalizedStringResource = "Switch ChoreLock Widget Tab"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Tab")
    var tab: String

    init() { self.tab = "chores" }
    init(tab: String) { self.tab = tab }

    func perform() async throws -> some IntentResult {
        WidgetTabStorage.activeTab = tab
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "widgetNavigationTime")
        WidgetCenter.shared.reloadTimelines(ofKind: "ChoreLockWidget")
        return .result()
    }
}

struct PageWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Page ChoreLock Widget List"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Tab") var tab: String
    @Parameter(title: "Delta") var delta: Int
    @Parameter(title: "Total Pages") var totalPages: Int

    init() { self.tab = "chores"; self.delta = 1; self.totalPages = 1 }
    init(tab: String, delta: Int, totalPages: Int) {
        self.tab = tab; self.delta = delta; self.totalPages = max(1, totalPages)
    }

    func perform() async throws -> some IntentResult {
        let safeTotal = max(1, totalPages)
        if tab.lowercased() == "life" {
            let cur = WidgetTabStorage.lifePage % safeTotal
            WidgetTabStorage.lifePage = (cur + delta + safeTotal) % safeTotal
        } else {
            let cur = WidgetTabStorage.choresPage % safeTotal
            WidgetTabStorage.choresPage = (cur + delta + safeTotal) % safeTotal
        }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "widgetNavigationTime")
        WidgetCenter.shared.reloadTimelines(ofKind: "ChoreLockWidget")
        return .result()
    }
}

struct SelectTimeBudgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Pick Chore Time Budget"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Minutes") var minutes: Int
    @Parameter(title: "Cycle Alternate") var cycleAlt: Bool

    init() { self.minutes = 0; self.cycleAlt = false }
    init(minutes: Int, cycleAlt: Bool = false) {
        self.minutes = minutes
        self.cycleAlt = cycleAlt
    }

    func perform() async throws -> some IntentResult {
        if cycleAlt {
            WidgetTabStorage.comboAltIndex += 1
        } else if WidgetTabStorage.selectedMinutes == minutes {
            WidgetTabStorage.selectedMinutes = 0
            WidgetTabStorage.comboAltIndex = 0
        } else {
            WidgetTabStorage.selectedMinutes = minutes
            WidgetTabStorage.comboAltIndex = 0
        }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "widgetNavigationTime")
        WidgetCenter.shared.reloadTimelines(ofKind: "ChoreLockWidget")
        return .result()
    }
}

// MARK: - Task, Snooze, Friction & Control Center Intents

struct CompleteChoreIntent: AppIntent {
    static var title: LocalizedStringResource = "Complete Chore"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Chore ID") var choreId: Int
    @Parameter(title: "Chore Title") var choreTitle: String
    @Parameter(title: "Requires Photo") var requirePhoto: Bool

    init() { self.choreId = 0; self.choreTitle = ""; self.requirePhoto = false }
    init(choreId: Int, choreTitle: String, requirePhoto: Bool = false) {
        self.choreId = choreId; self.choreTitle = choreTitle; self.requirePhoto = requirePhoto
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        if requirePhoto {
            return .result(dialog: "Open ChoreLock to snap photo proof for \(choreTitle).")
        }
        let res = await WidgetStatusLoader.postMutation(path: "/api/chores/\(choreId)/complete", body: [:])
        if let status = res.status {
            await WidgetLiveActivityUpdater.updateDaily(from: status)
        } else if let status = await WidgetStatusLoader.fetchStatus() {
            await WidgetLiveActivityUpdater.updateDaily(from: status)
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: "\(res.ok ? "Completed" : "Could not complete") \(choreTitle)")
    }
}

struct ToggleTodoIntent: AppIntent {
    static var title: LocalizedStringResource = "Complete Life Task"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Todo ID") var todoId: Int
    @Parameter(title: "Todo Title") var todoTitle: String
    @Parameter(title: "Store Name") var storeName: String

    init() { self.todoId = 0; self.todoTitle = ""; self.storeName = "" }
    init(todoId: Int, todoTitle: String, storeName: String = "") {
        self.todoId = todoId; self.todoTitle = todoTitle; self.storeName = storeName
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let res = await WidgetStatusLoader.postMutation(path: "/api/todos/\(todoId)/toggle", body: [:])
        if !storeName.isEmpty, let status = (res.status == nil ? await WidgetStatusLoader.fetchStatus() : res.status) {
            await WidgetLiveActivityUpdater.updateStore(storeName: storeName, from: status)
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: "\(res.ok ? "Checked off" : "Could not update") \(todoTitle)")
    }
}

struct SnoozeTardyIntent: AppIntent {
    static var title: LocalizedStringResource = "Snooze Overdue Item"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Kind") var kind: String
    @Parameter(title: "Item ID") var itemId: Int
    @Parameter(title: "Preset") var preset: String

    init() { self.kind = "chore"; self.itemId = 0; self.preset = "1h" }
    init(kind: String, itemId: Int, preset: String = "1h") {
        self.kind = kind; self.itemId = itemId; self.preset = preset
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let res = await WidgetStatusLoader.postMutation(
            path: "/api/tardy/snooze",
            body: ["kind": kind, "id": itemId, "preset": preset]
        )
        if let status = res.status {
            await WidgetLiveActivityUpdater.updateDaily(from: status)
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: res.ok ? "Snoozed for \(preset)" : "Could not snooze")
    }
}

struct AnswerFrictionMathIntent: AppIntent {
    static var title: LocalizedStringResource = "Answer Lock Screen Friction"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Chosen") var chosen: Int
    @Parameter(title: "Correct") var correct: Int

    init() { self.chosen = 0; self.correct = 0 }
    init(chosen: Int, correct: Int) { self.chosen = chosen; self.correct = correct }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let action = (chosen == correct) ? "pass" : "cooldown"
        let res = await WidgetStatusLoader.postMutation(
            path: "/api/friction/resolve",
            body: ["action": action]
        )
        if let status = (res.status == nil ? await WidgetStatusLoader.fetchStatus() : res.status) {
            await WidgetLiveActivityUpdater.updateDaily(from: status)
        }
        WidgetCenter.shared.reloadAllTimelines()
        if chosen == correct {
            return .result(dialog: res.ok ? "Passed — try knocking out one quick chore soon." : "Could not update friction.")
        }
        return .result(dialog: "Not quite — 20m cooldown started.")
    }
}

struct ToggleShopItemIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Shopping Item"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Item ID") var itemId: Int
    @Parameter(title: "Item Name") var itemName: String
    @Parameter(title: "Currently Checked") var currentlyChecked: Bool
    @Parameter(title: "Store Name") var storeName: String

    init() { self.itemId = 0; self.itemName = ""; self.currentlyChecked = false; self.storeName = "" }
    init(itemId: Int, itemName: String, currentlyChecked: Bool, storeName: String) {
        self.itemId = itemId; self.itemName = itemName; self.currentlyChecked = currentlyChecked; self.storeName = storeName
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let desired = !currentlyChecked
        let res = await WidgetStatusLoader.postMutation(
            path: "/api/shopping/items/\(itemId)/toggle",
            body: ["checked": desired]
        )
        if let status = (res.status == nil ? await WidgetStatusLoader.fetchStatus() : res.status) {
            await WidgetLiveActivityUpdater.updateStore(
                storeName: storeName,
                from: status,
                lastCheckedItemId: desired ? itemId : nil,
                lastCheckedItemName: desired ? itemName : nil
            )
        }
        WidgetCenter.shared.reloadAllTimelines()
        let verb = desired ? "Checked" : "Restored"
        return .result(dialog: "\(res.ok ? verb : "Could not update") \(itemName)")
    }
}

struct StartSweepIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Clutter Sweep"
    static var description = IntentDescription("Starts today's ChoreLock clutter sweep timer.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let day = df.string(from: Date())
        let res = await WidgetStatusLoader.postMutation(
            path: "/api/sweep/start",
            body: ["request_id": "widget-sweep-\(day)", "day": day]
        )
        if let status = (res.status == nil ? await WidgetStatusLoader.fetchStatus() : res.status) {
            await WidgetLiveActivityUpdater.updateDaily(from: status)
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: res.ok ? "Clutter sweep started" : "Could not start sweep")
    }
}

struct ManualHomeIntent: AppIntent {
    static var title: LocalizedStringResource = "I'm Home (ChoreLock)"
    static var description = IntentDescription("Confirms you're home in ChoreLock.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let res = await WidgetStatusLoader.postMutation(path: "/api/presence/manual-home", body: [:])
        if let status = (res.status == nil ? await WidgetStatusLoader.fetchStatus() : res.status) {
            await WidgetLiveActivityUpdater.updateDaily(from: status)
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: res.ok ? "Checked in at home" : "Could not reach ChoreLock")
    }
}

struct TakeOffDayIntent: AppIntent {
    static var title: LocalizedStringResource = "Take Today Off"
    static var description = IntentDescription("Uses one ChoreLock Off-Day pass for today.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let res = await WidgetStatusLoader.postMutation(path: "/api/off-day", body: [:])
        if let status = (res.status == nil ? await WidgetStatusLoader.fetchStatus() : res.status) {
            await WidgetLiveActivityUpdater.updateDaily(from: status)
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: res.ok ? "Off Day active — essentials still apply" : "Could not activate Off Day (check budget)")
    }
}
