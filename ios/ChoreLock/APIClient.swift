import Foundation
import UIKit
import WidgetKit

enum MutationResult: Equatable {
    case synced
    case queuedOffline
    case failed(String)

    var didSucceedOrQueue: Bool {
        switch self {
        case .synced, .queuedOffline: return true
        case .failed: return false
        }
    }
}

struct PendingPhotoCheck: Codable, Identifiable {
    let id: String
    let choreId: Int
    let choreTitle: String
    let isBefore: Bool
    let filename: String
    var bypassTimer: Bool? = nil
    var dueDate: String? = nil
}

struct PassCelebration: Identifiable, Equatable {
    let id = UUID()
    let choreTitle: String
    let message: String
    var isUnlockEvent: Bool = false
}

struct Confirmation1Notice: Identifiable, Equatable {
    let id = UUID()
    let choreTitle: String
    let minMinutes: Int
    let maxMinutes: Int
}

struct VerdictChatTurn: Identifiable {
    let id = UUID()
    let role: String   // "assistant" or "user"
    let text: String
    var photo: UIImage? = nil
    var photos: [UIImage] = []
}

struct PhotoVerdictSession: Identifiable {
    let id = UUID()
    let choreId: Int
    let choreTitle: String
    var attemptId: Int? = nil
    var verdictStatus: String = "needs_attention"
    var passed: Bool
    var photo: UIImage?
    var dueDate: String? = nil
    var advisory: Bool = false
    var messages: [VerdictChatTurn]
}

@MainActor
final class APIClient: ObservableObject {
    @Published var serverURL: String {
        didSet { UserDefaults.standard.set(serverURL, forKey: "chorelock_server_url") }
    }
    @Published var status: StatusResponse?
    @Published var localToday: String = APIClient.localTodayString()
    @Published var isLoading = false
    @Published var isVerifyingPhoto = false
    @Published var isCheckingKitchenPhoto = false
    @Published var isSendingVerdictReply = false
    @Published var isOffline = false
    @Published var pendingSyncCount = 0
    @Published var errorMessage: String?
    @Published var kitchenUploadError: String?
    @Published var lastKitchenAcceptedImage: UIImage?
    @Published var infoBanner: String?
    @Published var undoBannerMessage: String?
    private var undoCommitTask: Task<Void, Never>?
    private var undoRestoreHandler: (() -> Void)?
    private var toastDismissTask: Task<Void, Never>?
    private var bannerDismissTask: Task<Void, Never>?
    @Published var activeVerdictSession: PhotoVerdictSession?
    @Published var passCelebration: PassCelebration?
    @Published var confirmation1Notice: Confirmation1Notice?
    @Published var lastFailedPhotoEventId = UUID()
    @Published var choreProofStates: [Int: ChoreProofState] = [:]

    private var pendingOps: [PendingOp] = []
    private var pendingPhotos: [PendingPhotoCheck] = []
    private var isFlushingPhotos = false
    private var tempLocalId: Int = -1000
    private var dayChangeObserver: NSObjectProtocol?
    private var lastKnownRequirementsMet: Bool? = nil
    private let ownerToken = (Bundle.main.object(forInfoDictionaryKey: "LocalOwnerToken") as? String) ?? ""

    private var cacheDir: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("ChoreLockCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var photosCacheDir: URL {
        let dir = cacheDir.appendingPathComponent("photos", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var statusCacheURL: URL { cacheDir.appendingPathComponent("status_cache.json") }
    private var pendingOpsURL: URL { cacheDir.appendingPathComponent("pending_ops.json") }
    private var pendingPhotosURL: URL { cacheDir.appendingPathComponent("pending_photos.json") }

    init() {
        let saved = UserDefaults.standard.string(forKey: "chorelock_server_url")
        if let saved, !saved.isEmpty,
           !saved.contains("LocalValue03X"),
           !saved.contains("LocalValue02X"),
           !saved.contains("LocalValue00X") {
            self.serverURL = saved
        } else {
            self.serverURL = "https://LocalValue01X"
        }
        loadLocalCache()
        loadPendingOps()
        loadPendingPhotos()
        ensureCurrentLocalDay()
        dayChangeObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.significantTimeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.ensureCurrentLocalDay()
            }
        }
    }

    deinit {
        if let obs = dayChangeObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    // MARK: - Local Date Ownership (Phone-First Rollover)

    static func localTodayString(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.calendar = Calendar.current
        f.timeZone = TimeZone.current
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    static func parseLocalISODate(_ iso: String) -> Date? {
        let trimmed = iso.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 10 else { return nil }
        let f = DateFormatter()
        f.calendar = Calendar.current
        f.timeZone = TimeZone.current
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: String(trimmed.prefix(10)))
    }

    private static func daysBetween(_ fromISO: String, _ toDate: Date) -> Int {
        guard let start = parseLocalISODate(fromISO) else { return 0 }
        let cal = Calendar.current
        let d1 = cal.startOfDay(for: start)
        let d2 = cal.startOfDay(for: toDate)
        return cal.dateComponents([.day], from: d1, to: d2).day ?? 0
    }

    /// Rolls the cached/in-memory StatusResponse forward to the phone's current local calendar date
    /// immediately — without waiting on the server — so yesterday's completions, pass/fail pills,
    /// photos, and pacing state never linger after midnight or when reopening offline.
    func ensureCurrentLocalDay(now: Date = Date()) {
        let todayStr = APIClient.localTodayString(now)
        if localToday != todayStr {
            localToday = todayStr
        }
        guard var s = status, s.today != todayStr else { return }

        // Calendar weekday: 1=Sun, 2=Mon ... 7=Sat -> convert to 0=Mon ... 6=Sun (matches server)
        let wd = (Calendar.current.component(.weekday, from: now) + 5) % 7

        s.today = todayStr
        s.stage = 0
        s.loudAlarm = false
        s.pcLocked = false
        s.entertainmentLocked = false

        for idx in s.chores.indices {
            var c = s.chores[idx]
            let lastComp = (c.lastCompletedDate ?? "").trimmingCharacters(in: .whitespaces)
            let pushed = (c.pushedToDate ?? "").trimmingCharacters(in: .whitespaces)
            let onceStr = (c.onceDate ?? "").trimmingCharacters(in: .whitespaces)
            let dateMode = (c.dateMode ?? "start").trimmingCharacters(in: .whitespaces).lowercased()

            var dueToday = false
            var dueDateStr = todayStr
            var preserveDoneForDueDate = false

            if c.scheduleType == "daily" {
                dueToday = true
                dueDateStr = todayStr
            } else if !pushed.isEmpty {
                if pushed > todayStr {
                    dueToday = false
                    dueDateStr = pushed
                } else if pushed == todayStr {
                    dueToday = true
                    dueDateStr = todayStr
                    preserveDoneForDueDate = (lastComp == pushed)
                } else if lastComp != pushed {
                    dueToday = true
                    dueDateStr = pushed
                } else {
                    dueToday = false
                    dueDateStr = pushed
                }
            } else if c.scheduleType == "once" {
                if onceStr.isEmpty {
                    dueToday = false
                } else if dateMode == "due" {
                    dueDateStr = onceStr
                    if lastComp == onceStr {
                        dueToday = (onceStr == todayStr)
                        preserveDoneForDueDate = true
                    } else {
                        dueToday = true
                    }
                } else {
                    dueDateStr = onceStr
                    if onceStr == todayStr {
                        dueToday = true
                        preserveDoneForDueDate = (lastComp == onceStr)
                    } else if onceStr < todayStr && lastComp != onceStr {
                        dueToday = true
                    } else {
                        dueToday = false
                    }
                }
            } else if wd == 6 {
                // Sunday: daily chores only (pushed/once handled above)
                dueToday = false
            } else if c.scheduleType == "weekly" {
                let days = Set((c.scheduleDays ?? "").split(separator: ",").compactMap {
                    Int($0.trimmingCharacters(in: .whitespaces))
                })
                dueToday = days.contains(wd)
            } else if c.scheduleType == "interval" {
                let interval = max(1, c.intervalDays)
                let sched = (c.scheduledDate ?? "").trimmingCharacters(in: .whitespaces)
                if !sched.isEmpty {
                    dueToday = (todayStr >= sched)
                } else if !lastComp.isEmpty {
                    dueToday = APIClient.daysBetween(lastComp, now) >= interval
                } else {
                    dueToday = true
                }
            } else {
                dueToday = true
            }

            c.dueToday = dueToday

            if preserveDoneForDueDate && lastComp == dueDateStr {
                c.completedToday = true
            } else {
                c.completedToday = false
                c.completion = nil
                c.lastAttempt = nil
                c.hasBeforePhoto = false
                c.beforeTakenAt = ""
            }

            if var subs = c.subtasks {
                for si in subs.indices {
                    subs[si].doneToday = false
                }
                c.subtasks = subs
            }

            if !c.completedToday {
                var anchor = ""
                if !pushed.isEmpty && pushed <= todayStr {
                    anchor = pushed
                } else if c.scheduleType == "once" && !onceStr.isEmpty && onceStr <= todayStr {
                    anchor = onceStr
                }
                c.daysOverdue = anchor.isEmpty ? 0 : max(0, APIClient.daysBetween(anchor, now))
            } else {
                c.daysOverdue = 0
            }

            s.chores[idx] = c
        }

        // Recompute daily pacing counts locally for the new day
        let accountableDue = s.chores.filter { c in
            guard c.dueToday && !c.isMaintenance else { return false }
            if c.scheduleType == "once",
               (c.dateMode ?? "start").trimmingCharacters(in: .whitespaces).lowercased() == "due",
               let onceStr = c.onceDate?.trimmingCharacters(in: .whitespaces),
               !onceStr.isEmpty,
               onceStr >= todayStr {
                return false
            }
            return true
        }
        let doneCount = accountableDue.filter(\.completedToday).count
        let remainingCount = accountableDue.count - doneCount

        s.pacing.stage = 0
        s.pacing.checkedIn = false
        s.pacing.checkedInAt = ""
        s.pacing.choreStartAt = ""
        s.pacing.lowEnergy = false
        s.pacing.lowEnergySatisfied = false
        s.pacing.slotMinutes = 0
        s.pacing.nextDeadline = ""
        s.pacing.doneCount = doneCount
        s.pacing.remainingCount = remainingCount
        s.pacing.photoVerifiedToday = false
        s.pacing.canSnooze = false
        s.pacing.snoozeCount = 0
        s.pacing.arrivalCheckNeeded = false
        s.pacing.arrivalSinkChecked = false
        s.pacing.arrivalDishwasherChecked = false
        s.pacing.arrivalStartTimerNeeded = false
        let freshHeadline = remainingCount == 0
            ? "All accountable chores for today are done!"
            : "Tap 'I'm Home' when you get home to map out today's pacing."
        s.pacing.headline = freshHeadline
        s.inconsolableMessage = freshHeadline

        if s.journal.today.date != todayStr {
            s.journal.today = JournalEntry(date: todayStr, mood: 0, content: "", wordCount: 0)
            s.journal.dueNow = false
        }

        status = s
        applyOptimisticPhotoStates()
        saveLocalCache()
    }

    private func authorizedRequest(url: URL, method: String = "GET", timeout: TimeInterval = 15) -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = timeout
        req.setValue(ownerToken, forHTTPHeaderField: "X-Owner-Token")
        return req
    }

    private var baseURL: String {
        serverURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    private func nextLocalId() -> Int {
        tempLocalId = PendingOp.nextID(after: tempLocalId)
        return tempLocalId
    }

    // MARK: - Local Offline Persistence

    private func loadLocalCache() {
        if let data = try? Data(contentsOf: statusCacheURL),
           let decoded = try? JSONDecoder().decode(StatusResponse.self, from: data) {
            self.status = decoded
            return
        }
        // Seed an immediately usable empty local state even before the very first sync
        let today = APIClient.localTodayString()
        self.status = StatusResponse(
            serverTime: "",
            today: String(today),
            stage: 0,
            loudAlarm: false,
            pcLocked: false,
            entertainmentLocked: false,
            lockoutEnabled: true,
            hasGeminiKey: false,
            inconsolableMessage: "Ready whenever you are.",
            homeResetTip: "Done beats spotless.",
            pacing: PacingInfo(
                stage: 0, checkedIn: false, checkedInAt: "", choreStartAt: "", targetFinishTime: "15:00",
                lowEnergy: false, lowEnergySatisfied: false, lowEnergyUsedThisWeek: 0,
                lowEnergyLimit: 3, reschedulesUsedThisWeek: 0, reschedulesLimit: 3,
                slotMinutes: 0, nextDeadline: "", remainingCount: 0,
                doneCount: 0, photoVerifiedToday: false, canSnooze: false, slackMinutes: 0, maxStartDelayMinutes: 90, snoozeCount: 0,
                arrivalCheckNeeded: false, arrivalSinkChecked: false, arrivalDishwasherChecked: false, arrivalStartTimerNeeded: false, headline: "Ready."
            ),
            reschedulePattern: nil,
            contacts: ContactsInfo(LocalValue09XFacetime: "", ownerFacetime: "", ownerName: "You"),
            chores: [],
            shoppingLists: [ShoppingList(id: 1, name: "Main Shopping List", isTemporary: false, autoClear: false, items: [])],
            archivedLists: [],
            triage: nil,
            locations: [],
            todos: [],
            LocalValue09XTasks: [],
            recipes: [],
            documents: [],
            calendarEvents: [],
            finances: FinancesBundle(month: String(today.prefix(7)), monthIncome: 0, monthExpense: 0, monthNet: 0, transactions: []),
            journal: JournalBundle(
                today: JournalEntry(date: String(today), mood: 3, content: "", wordCount: 0),
                promptTime: "21:00",
                dueNow: false,
                history: []
            )
        )
    }

    private var lastWidgetReloadAt: Date = .distantPast

    private func saveLocalCache() {
        guard let status, let data = try? JSONEncoder().encode(status) else { return }
        try? data.write(to: statusCacheURL, options: .atomic)
        let now = Date()
        if now.timeIntervalSince(lastWidgetReloadAt) >= 3.0 {
            lastWidgetReloadAt = now
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private func loadPendingOps() {
        if let data = try? Data(contentsOf: pendingOpsURL),
           let ops = try? JSONDecoder().decode([PendingOp].self, from: data) {
            pendingOps = ops
            tempLocalId = min(tempLocalId, ops.compactMap(\.tempLocalId).min() ?? tempLocalId)
            pendingSyncCount = ops.count
        }
    }

    private func savePendingOps() {
        pendingSyncCount = pendingOps.count + pendingPhotos.count
        if let data = try? JSONEncoder().encode(pendingOps) {
            try? data.write(to: pendingOpsURL, options: .atomic)
        }
    }

    private func enqueueOp(method: String, path: String, bodyData: Data?, tempLocalId: Int? = nil) {
        var op = PendingOp(method: method, path: path, bodyData: bodyData, tempLocalId: tempLocalId)
        if let target = path.components(separatedBy: "/").compactMap({ Int($0) }).first(where: { $0 < 0 }),
           let id = resolvedIDs[target] {
            op = op.resolving(target, to: id)
        }
        pendingOps.append(op)
        savePendingOps()
    }

    private var flushingOps = false
    private var resolvedIDs: [Int: Int] = [:]

    private func resolve(_ temporary: Int, to id: Int) {
        resolvedIDs[temporary] = id
        pendingOps = pendingOps.map { $0.resolving(temporary, to: id) }
    }

    private func flushPendingOps() async {
        guard !flushingOps, !pendingOps.isEmpty else { return }
        flushingOps = true
        defer { flushingOps = false }
        // Only remove the acknowledged head. An await allows other actions to append.
        while let op = pendingOps.first {
            guard !op.path.contains("/-"), let url = URL(string: "\(baseURL)\(op.path)") else {
                errorMessage = "Waiting for a local item to sync."
                return
            }
            var req = authorizedRequest(url: url, method: op.method, timeout: 10)
            if let body = op.bodyData {
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                req.httpBody = body
            }
            do {
                let (data, response) = try await URLSession.shared.data(for: req)
                guard let http = response as? HTTPURLResponse,
                      !PendingOp.shouldRetry(http.statusCode) else { return }
                if (200...299).contains(http.statusCode) {
                    if let temp = op.tempLocalId {
                        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                              let id = obj["id"] as? Int, id > 0 else { return }
                        resolve(temp, to: id)
                    }
                } else if (400...499).contains(http.statusCode) {
                    if let temp = op.tempLocalId {
                        pendingOps.removeAll { $0.path.components(separatedBy: "/").contains(String(temp)) }
                    }
                    showTransientBanner("An offline change was rejected (HTTP \(http.statusCode)).")
                } else { return }
                pendingOps.removeFirst()
                savePendingOps()
            } catch { return }
        }
    }

    // MARK: - Sync / Refresh

    private func loadPendingPhotos() {
        if let data = try? Data(contentsOf: pendingPhotosURL),
           let decoded = try? JSONDecoder().decode([PendingPhotoCheck].self, from: data) {
            pendingPhotos = decoded
            pendingSyncCount = pendingOps.count + pendingPhotos.count
            applyOptimisticPhotoStates()
        }
    }

    private func savePendingPhotos() {
        if let data = try? JSONEncoder().encode(pendingPhotos) {
            try? data.write(to: pendingPhotosURL, options: .atomic)
        }
        pendingSyncCount = pendingOps.count + pendingPhotos.count
    }

    private func applyOptimisticPhotoStates() {
        guard status != nil else { return }
        let localFmt = DateFormatter()
        localFmt.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        let nowIso = localFmt.string(from: Date())
        let pendingIds = Set(pendingPhotos.map(\.choreId))

        // Clear stale savedOnPhone markers for chores no longer queued
        for (cid, state) in choreProofStates {
            if case .savedOnPhone = state, !pendingIds.contains(cid) {
                choreProofStates[cid] = nil
            }
        }

        // Never mark queued photos as completedToday — show honest "Saved on phone" until server verifies.
        for p in pendingPhotos {
            if p.isBefore {
                if let idx = status?.chores.firstIndex(where: { $0.id == p.choreId }) {
                    status?.chores[idx].hasBeforePhoto = true
                    if (status?.chores[idx].beforeTakenAt ?? "").isEmpty {
                        status?.chores[idx].beforeTakenAt = nowIso
                    }
                }
            } else {
                if case .checking = choreProofStates[p.choreId] {
                    continue
                }
                if case .savedOnPhone(let existingErr) = choreProofStates[p.choreId] {
                    choreProofStates[p.choreId] = .savedOnPhone(error: existingErr)
                } else {
                    choreProofStates[p.choreId] = .savedOnPhone(error: nil)
                }
            }
        }
    }

    private func applyServerStatus(_ decoded: StatusResponse) {
        let prevMet = lastKnownRequirementsMet
        let nowMet = decoded.isRequirementsMet
        status = decoded
        lastKnownRequirementsMet = nowMet
        ensureCurrentLocalDay()
        applyOptimisticPhotoStates()
        saveLocalCache()
        syncNotifications(for: decoded)

        // Reserve strongest haptic exclusively for an authentic server-confirmed unlock transition.
        if let prevMet, !prevMet && nowMet {
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            triggerInlineToast(
                choreTitle: "Phone Unlocked",
                message: "All daily photo checks verified.",
                isUnlockEvent: true
            )
        }
    }

    private func triggerInlineToast(choreTitle: String, message: String, isUnlockEvent: Bool = false) {
        if !isUnlockEvent {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        let shortMsg = message.trimmingCharacters(in: .whitespacesAndNewlines)
        passCelebration = PassCelebration(
            choreTitle: choreTitle,
            message: shortMsg.isEmpty ? "Verified" : shortMsg,
            isUnlockEvent: isUnlockEvent
        )
        toastDismissTask?.cancel()
        toastDismissTask = Task {
            try? await Task.sleep(nanoseconds: isUnlockEvent ? 2_400_000_000 : 1_800_000_000)
            guard !Task.isCancelled else { return }
            passCelebration = nil
        }
    }

    private func triggerPassCelebration(choreTitle: String, message: String) {
        triggerInlineToast(choreTitle: choreTitle, message: message, isUnlockEvent: false)
    }

    func retryPendingPhotos() async {
        nextPhotoQueueRetryAt = .distantPast
        await flushPendingPhotos()
    }

    func refresh() async {
        ensureCurrentLocalDay()
        await LocationGeofenceManager.shared.refreshHomePresence()
        await flushPendingOps()
        await flushPendingPhotos()
        guard let url = URL(string: "\(baseURL)/api/status") else { return }
        let req = authorizedRequest(url: url, method: "GET", timeout: 10)
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else { return }
            let decoded = try JSONDecoder().decode(StatusResponse.self, from: data)
            // Always apply authoritative server status so a stuck pendingOp cannot freeze the UI.
            applyServerStatus(decoded)
            LiveActivityManager.shared.syncDailyActivity(from: decoded)
            LiveActivityManager.shared.syncStoreActivityIfActive(from: decoded)
            isOffline = false
            errorMessage = nil
        } catch {
            // Stay completely usable offline using local cache!
            isOffline = true
        }
    }

    private func syncNotifications(for decoded: StatusResponse) {
        let isDelayed = decoded.presenceState?.code == "delayed"
        let isManualHome = decoded.presenceState?.isManualHome == true
        let homeTriggered = !isDelayed && (isManualHome || (LocationGeofenceManager.shared.hasCurrentHomeWiFi
            && decoded.pacing.homeWiFiConfirmed == true))
        let dailyDue = decoded.chores.filter {
            $0.dueToday && !$0.isMaintenance && $0.planKind != "journal"
        }
        let doneDailyCount = dailyDue.filter(\.completedToday).count
        let remainingEssentials = remainingEssentialCount(for: decoded)
        let sweepRunning = (decoded.score?.sweepUntil ?? 0) > Int(Date().timeIntervalSince1970)
        let isOffDay = decoded.offDayStatus?.activeToday == true
        let weekDots = NotificationManager.shared.formatWeekDots(
            from: decoded.effectiveMomentum30 ?? decoded.score?.momentum30,
            todayISO: decoded.today
        )
        NotificationManager.shared.cacheDailySummary(
            remainingCount: remainingEssentials,
            doneCount: doneDailyCount,
            weekDotsLine: weekDots,
            todayISO: decoded.today
        )
        NotificationManager.shared.syncEveningJournalNotification(
            promptTime: decoded.journal.promptTime,
            todayISO: decoded.today,
            nightsThisWeek: decoded.score?.journalThisWeek ?? 0,
            doneToday: decoded.journal.today.wordCount >= 30,
            requiredTonight: decoded.score?.journalRequiredTonight ?? false,
            homeTriggered: homeTriggered
        )
        NotificationManager.shared.syncHomeLockAlert(
            locked: decoded.isPhoneLocked && decoded.pacing.homeWiFiConfirmed == true,
            requirementsMet: decoded.isRequirementsMet,
            lockAt: decoded.pacing.lockAt,
            message: decoded.unlock?.reason ?? decoded.inconsolableMessage,
            isAtHome: homeTriggered
        )
        NotificationManager.shared.syncStartWorkNudges(
            isAtHome: homeTriggered,
            isOffDay: isOffDay,
            remainingCount: remainingEssentials,
            doneCount: doneDailyCount,
            sweepRunning: sweepRunning,
            weekDotsLine: weekDots
        )
        NotificationManager.shared.syncTardyEscalationNotifications(
            items: decoded.tardyItems ?? [],
            isAtHome: homeTriggered,
            remainingEssentials: remainingEssentials
        )
        if decoded.pacing.arrivalCheckNeeded != true {
            NotificationManager.shared.cancelArrivalKitchenPesters()
        }
    }

    private func remainingEssentialCount(for status: StatusResponse) -> Int {
        if let count = status.score?.essentialsRemainingCount { return max(0, count) }
        return status.chores.filter { chore in
            chore.dueToday
                && !chore.completedToday
                && !chore.isMaintenance
                && (chore.category == "daily" || chore.scheduleType == "daily")
                && chore.planKind != "journal"
                && chore.planKind != "sweep"
        }.count
    }

    // MARK: - Off-Day, Sick Day & Friction Gate

    @discardableResult
    func takeOffDay(date: String? = nil) async -> MutationResult {
        var body: [String: Any] = [:]
        if let date, !date.isEmpty { body["date"] = date }
        let res = await sendOrQueue(method: "POST", path: "/api/off-day", body: body, queueIfOffline: false)
        reportMutation(res, syncedMessage: "Off-Day pass used")
        if case .synced = res { await refresh() }
        return res
    }

    @discardableResult
    func cancelOffDay(date: String? = nil) async -> MutationResult {
        var body: [String: Any] = [:]
        if let date, !date.isEmpty { body["date"] = date }
        let res = await sendOrQueue(method: "DELETE", path: "/api/off-day", body: body, queueIfOffline: false)
        reportMutation(res, syncedMessage: "Off-Day cancelled")
        if case .synced = res { await refresh() }
        return res
    }

    @discardableResult
    func takeSickDay(reason: String = "") async -> MutationResult {
        let res = await sendOrQueue(
            method: "POST",
            path: "/api/sick-day",
            body: ["reason": reason],
            queueIfOffline: false
        )
        reportMutation(res, syncedMessage: "Sick Day granted")
        if case .synced = res { await refresh() }
        return res
    }

    func fetchFrictionPrompt() async -> FrictionPromptResponse? {
        guard let url = URL(string: "\(baseURL)/api/friction-prompt") else { return nil }
        let req = authorizedRequest(url: url, method: "GET", timeout: 10)
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else { return nil }
            return try JSONDecoder().decode(FrictionPromptResponse.self, from: data)
        } catch {
            return nil
        }
    }

    @discardableResult
    func resolveFriction(action: String, appName: String? = nil) async -> FrictionState? {
        guard let url = URL(string: "\(baseURL)/api/friction/resolve") else { return nil }
        var req = authorizedRequest(url: url, method: "POST", timeout: 10)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = ["action": action]
        if let appName, !appName.isEmpty { body["app_name"] = appName }
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        struct ResolveResponse: Decodable {
            let ok: Bool?
            let action: String?
            let friction: FrictionState?
            let status: StatusResponse?
        }
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                let serverErr = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
                errorMessage = serverErr ?? "Could not update friction state."
                return nil
            }
            let decoded = try JSONDecoder().decode(ResolveResponse.self, from: data)
            if let updated = decoded.status {
                applyServerStatus(updated)
                LiveActivityManager.shared.syncDailyActivity(from: updated)
                LiveActivityManager.shared.syncStoreActivityIfActive(from: updated)
            }
            isOffline = false
            errorMessage = nil
            return decoded.friction
        } catch {
            errorMessage = "Needs a connection for the friction step."
            return nil
        }
    }

    // MARK: - Pacing & Chores

    func checkInHome() async {
        let res = await sendOrQueue(method: "POST", path: "/api/checkin", body: [:])
        if status?.pacing.arrivalCheckNeeded == true {
            NotificationManager.shared.scheduleArrivalKitchenPesters()
        }
        reportMutation(res, syncedMessage: "Checked in!")
    }

    func triggerManualHome() async {
        let result = await sendOrQueue(
            method: "POST",
            path: "/api/presence/manual-home",
            body: [:],
            queueIfOffline: false
        )
        if case .synced = result {
            await refresh()
            showTransientBanner("Checked in at home")
        }
    }

    func delayEnforcementUntil1PM() async {
        let result = await sendOrQueue(
            method: "POST",
            path: "/api/presence/delay-1pm",
            body: [:],
            queueIfOffline: false
        )
        if case .synced = result {
            await refresh()
            showTransientBanner("Delayed until 1:00 PM")
        }
    }

    func saveHomeLocation(latitude: Double, longitude: Double, address: String = "Current Location", radiusMeters: Double = 150) async {
        let res = await sendOrQueue(method: "POST", path: "/api/locations", body: [
            "name": "Home",
            "address": address,
            "latitude": latitude,
            "longitude": longitude,
            "radius_meters": radiusMeters,
            "trigger_type": "home",
        ])
        reportMutation(res, syncedMessage: "Home geofence saved!")
    }

    func setChoreStartTimer(minutes: Int) async {
        guard let url = URL(string: "\(baseURL)/api/pacing/start-timer") else { return }
        var req = authorizedRequest(url: url, method: "POST", timeout: 12)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["minutes": minutes])
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return }
            if (200...299).contains(http.statusCode),
               let decoded = try? JSONDecoder().decode(StatusWrapper.self, from: data) {
                status = decoded.status
                applyOptimisticPhotoStates()
                saveLocalCache()
                infoBanner = minutes == 0 ? "Starting chores now!" : "Settle-in timer set for \(minutes) min."
            }
        } catch {
            infoBanner = "Could not set start timer (offline)."
        }
    }

    func snoozePacing(minutes: Int = 15) async {
        guard let url = URL(string: "\(baseURL)/api/pacing/snooze") else { return }
        var req = authorizedRequest(url: url, method: "POST", timeout: 12)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["minutes": minutes])
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return }
            if (200...299).contains(http.statusCode),
               let decoded = try? JSONDecoder().decode(StatusWrapper.self, from: data) {
                status = decoded.status
                applyOptimisticPhotoStates()
                saveLocalCache()
                infoBanner = "Snoozed alarm!"
            } else if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let err = obj["error"] as? String {
                errorMessage = err
            }
        } catch {
            errorMessage = "Needs a connection to snooze."
        }
    }

    func toggleLowEnergy() async {
        let current = status?.pacing.lowEnergy ?? false
        await sendOrQueue(method: "POST", path: "/api/low-energy", body: ["enabled": !current])
    }

    func reasonWithGemini(message: String) async {
        guard let url = URL(string: "\(baseURL)/api/low-energy/reason") else { return }
        var req = authorizedRequest(url: url, method: "POST", timeout: 30)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["message": message])
        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            let decoded = try JSONDecoder().decode(LowEnergyReasonResponse.self, from: data)
            status = decoded.status
            saveLocalCache()
            infoBanner = (decoded.verdict.approved ? "Approved: " : "Gemini: ") + decoded.verdict.reply
        } catch {
            errorMessage = "Needs connection to talk to Gemini."
        }
    }

    func completeChore(_ chore: Chore, dueDate: String? = nil) async {
        if let idx = status?.chores.firstIndex(where: { $0.id == chore.id }) {
            status?.chores[idx].completedToday = true
            saveLocalCache()
        }
        var body: [String: Any] = [:]
        if let dueDate, !dueDate.isEmpty { body["due_date"] = dueDate }
        await sendOrQueue(method: "POST", path: "/api/chores/\(chore.id)/complete", body: body)
        if let rems = status?.reminders { NotificationManager.shared.syncAssistantReminders(rems) }
    }

    func uncompleteChore(_ chore: Chore, dueDate: String? = nil) async {
        if let idx = status?.chores.firstIndex(where: { $0.id == chore.id }) {
            status?.chores[idx].completedToday = false
            saveLocalCache()
        }
        var body: [String: Any] = [:]
        if let dueDate, !dueDate.isEmpty { body["due_date"] = dueDate }
        await sendOrQueue(method: "POST", path: "/api/chores/\(chore.id)/uncomplete", body: body)
    }

    func pushChoreToCatchup(_ chore: Chore) async {
        let res = await sendOrQueue(method: "POST", path: "/api/chores/\(chore.id)/push", body: [:])
        reportMutation(res, syncedMessage: "Pushed \(chore.title) to next catch-up day.")
    }

    func rescheduleChore(_ chore: Chore, targetDate: String, dateMode: String? = nil, dueTime: String? = nil) async -> String? {
        guard let url = URL(string: "\(baseURL)/api/chores/\(chore.id)/reschedule") else {
            return "Invalid server URL"
        }
        var req = authorizedRequest(url: url, method: "POST", timeout: 15)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var payload: [String: Any] = ["target_date": targetDate]
        if let dateMode { payload["date_mode"] = dateMode }
        if let dueTime, !dueTime.isEmpty { payload["due_time"] = dueTime }
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return "No response from server." }
            if (200...299).contains(http.statusCode) {
                if let decoded = try? JSONDecoder().decode(StatusWrapper.self, from: data) {
                    status = decoded.status
                    applyOptimisticPhotoStates()
                    saveLocalCache()
                    LiveActivityManager.shared.syncDailyActivity(from: decoded.status)
                    LiveActivityManager.shared.syncStoreActivityIfActive(from: decoded.status)
                }
                infoBanner = "Moved \(chore.title) to \(targetDate)."
                return nil
            }
            if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let err = obj["error"] as? String {
                return err
            }
            return "Could not reschedule (HTTP \(http.statusCode))."
        } catch {
            return "Needs a connection to reschedule."
        }
    }

    func addSubtask(choreId: Int, title: String, points: Int = 0) async {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        await sendOrQueue(method: "POST", path: "/api/chores/\(choreId)/subtasks", body: ["title": trimmed, "points": max(0, points)])
        await refresh()
    }

    func updateSubtask(choreId: Int, subtaskId: Int, title: String? = nil, points: Int? = nil) async {
        var body: [String: Any] = [:]
        if let t = title { body["title"] = t }
        if let p = points { body["points"] = max(0, p) }
        if let cIdx = status?.chores.firstIndex(where: { $0.id == choreId }),
           var subs = status?.chores[cIdx].subtasks,
           let sIdx = subs.firstIndex(where: { $0.id == subtaskId }),
           let p = points {
            subs[sIdx].points = max(0, p)
            status?.chores[cIdx].subtasks = subs
            saveLocalCache()
        }
        await sendOrQueue(method: "POST", path: "/api/subtasks/\(subtaskId)/update", body: body)
        await refresh()
    }

    func splitSubtasksEvenly(choreId: Int, totalPoints: Int? = nil) async {
        var body: [String: Any] = [:]
        if let tp = totalPoints { body["total_points"] = max(0, tp) }
        await sendOrQueue(method: "POST", path: "/api/chores/\(choreId)/subtasks/split-evenly", body: body)
        await refresh()
    }

    func toggleSubtask(choreId: Int, subtaskId: Int) async {
        if let cIdx = status?.chores.firstIndex(where: { $0.id == choreId }),
           var subs = status?.chores[cIdx].subtasks,
           let sIdx = subs.firstIndex(where: { $0.id == subtaskId }) {
            subs[sIdx].doneToday.toggle()
            status?.chores[cIdx].subtasks = subs
            saveLocalCache()
        }
        await sendOrQueue(method: "POST", path: "/api/subtasks/\(subtaskId)/toggle", body: [:])
    }

    func deleteSubtask(choreId: Int, subtaskId: Int) async {
        if let cIdx = status?.chores.firstIndex(where: { $0.id == choreId }),
           var subs = status?.chores[cIdx].subtasks {
            subs.removeAll { $0.id == subtaskId }
            status?.chores[cIdx].subtasks = subs
            saveLocalCache()
        }
        await sendOrQueue(method: "DELETE", path: "/api/subtasks/\(subtaskId)", body: nil)
    }

    func submitChoreReasoning(chore: Chore, message: String, image: UIImage? = nil) async -> (passed: Bool, reply: String) {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (!trimmed.isEmpty || image != nil),
              let url = URL(string: "\(baseURL)/api/chores/\(chore.id)/verify-reply") else {
            return (false, "Enter a note or attach a follow-up photo.")
        }
        var req = authorizedRequest(url: url, method: "POST", timeout: 60)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var payload: [String: Any] = ["message": trimmed]
        if let img = image, let jpeg = resizedJPEG(img, maxDimension: 1280, quality: 0.78) {
            payload["image_base64"] = jpeg.base64EncodedString()
            payload["mime_type"] = "image/jpeg"
        }
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return (false, "No response from server.") }
            if (200...299).contains(http.statusCode),
               let decoded = try? JSONDecoder().decode(PhotoVerifyResponse.self, from: data) {
                if let serverStatus = decoded.status {
                    status = serverStatus
                }
                applyOptimisticPhotoStates()
                saveLocalCache()
                if decoded.passed {
                    NotificationManager.shared.cancelFailureAlerts(for: chore.id)
                    triggerPassCelebration(choreTitle: chore.title, message: decoded.verdict.reason)
                }
                let text = decoded.passed ? decoded.verdict.reason : (decoded.verdict.roast.isEmpty ? decoded.verdict.reason : decoded.verdict.roast)
                return (decoded.passed, text)
            }
            if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let err = obj["error"] as? String {
                return (false, err)
            }
            return (false, "Could not evaluate reasoning (HTTP \(http.statusCode)).")
        } catch {
            return (false, "Needs a connection to reason with Gemini.")
        }
    }

    func saveChoreNote(_ chore: Chore, note: String) async {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if let idx = status?.chores.firstIndex(where: { $0.id == chore.id }) {
            status?.chores[idx].note = trimmed
            saveLocalCache()
        }
        await sendOrQueue(method: "POST", path: "/api/chores/\(chore.id)/note", body: ["note": trimmed])
    }

    // MARK: - LocalValue08X's Tasks Tab

    func addLocalValue08XTask(title: String, isUrgent: Bool = false) async {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let local = LocalValue08XTask(
            id: nextLocalId(),
            title: trimmed,
            notes: "",
            dueDate: "",
            done: false,
            isUrgent: isUrgent,
            addedBy: status?.contacts.ownerName ?? "You",
            createdAt: nil
        )
        var list = status?.LocalValue09XTasks ?? []
        list.insert(local, at: 0)
        status?.LocalValue09XTasks = list
        saveLocalCache()
        await sendOrQueue(method: "POST", path: "/api/LocalValue09X-tasks", body: [
            "title": trimmed,
            "is_urgent": isUrgent,
        ])
    }

    func toggleLocalValue08XTask(_ task: LocalValue08XTask) async {
        if let idx = status?.LocalValue09XTasks?.firstIndex(where: { $0.id == task.id }) {
            status?.LocalValue09XTasks?[idx].done.toggle()
            saveLocalCache()
        }
        await sendOrQueue(method: "POST", path: "/api/LocalValue09X-tasks/\(task.id)/toggle", body: [:])
    }

    func deleteLocalValue08XTask(_ task: LocalValue08XTask) async {
        status?.LocalValue09XTasks?.removeAll { $0.id == task.id }
        saveLocalCache()
        await sendOrQueue(method: "DELETE", path: "/api/LocalValue09X-tasks/\(task.id)", body: nil)
    }

    func fetchLastChorePhoto(choreId: Int) async -> UIImage? {
        guard let url = URL(string: "\(baseURL)/api/chores/\(choreId)/last-photo") else { return nil }
        let req = authorizedRequest(url: url, method: "GET", timeout: 15)
        if let (data, resp) = try? await URLSession.shared.data(for: req),
           let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
           let img = UIImage(data: data) {
            return img
        }
        return nil
    }

    func uploadBeforePhoto(for chore: Chore, image: UIImage) async {
        guard let jpeg = resizedJPEG(image, maxDimension: 1280, quality: 0.78) else { return }
        let filename = "before_\(chore.id)_\(Int(Date().timeIntervalSince1970 * 1000)).jpg"
        let fileURL = photosCacheDir.appendingPathComponent(filename)
        try? jpeg.write(to: fileURL, options: .atomic)

        pendingPhotos.append(PendingPhotoCheck(
            id: UUID().uuidString,
            choreId: chore.id,
            choreTitle: chore.title,
            isBefore: true,
            filename: filename,
            bypassTimer: false,
            dueDate: localToday
        ))
        applyOptimisticPhotoStates()
        savePendingPhotos()
        saveLocalCache()

        let minSec = max(60, chore.minPhotoGapSeconds ?? 60)
        let maxSec = chore.maxPhotoGapSeconds ?? 0
        confirmation1Notice = Confirmation1Notice(
            choreTitle: chore.title,
            minMinutes: max(1, minSec / 60),
            maxMinutes: maxSec / 60
        )
        NotificationManager.shared.scheduleConfirmation2Ready(
            choreId: chore.id,
            choreTitle: chore.title,
            delaySeconds: minSec
        )

        await flushPendingPhotos()
    }

    func verifyPhoto(for chore: Chore, image: UIImage, bypassTimer: Bool = false) async {
        guard let jpeg = resizedJPEG(image, maxDimension: 1280, quality: 0.78) else { return }
        let filename = "after_\(chore.id)_\(Int(Date().timeIntervalSince1970 * 1000)).jpg"
        let fileURL = photosCacheDir.appendingPathComponent(filename)
        try? jpeg.write(to: fileURL, options: .atomic)

        NotificationManager.shared.cancelFailureAlerts(for: chore.id)
        pendingPhotos.append(PendingPhotoCheck(
            id: UUID().uuidString,
            choreId: chore.id,
            choreTitle: chore.title,
            isBefore: false,
            filename: filename,
            bypassTimer: bypassTimer,
            dueDate: localToday
        ))
        // Keep honest "Saved on phone" state until server verifies
        choreProofStates[chore.id] = .savedOnPhone(error: nil)
        applyOptimisticPhotoStates()
        savePendingPhotos()
        saveLocalCache()
        nextPhotoQueueRetryAt = .distantPast

        await flushPendingPhotos()
    }

    private var nextPhotoQueueRetryAt: Date = .distantPast

    private func flushPendingPhotos() async {
        guard !isFlushingPhotos, !pendingPhotos.isEmpty else { return }
        guard Date() >= nextPhotoQueueRetryAt else { return }
        isFlushingPhotos = true
        defer { isFlushingPhotos = false }

        while let item = pendingPhotos.first {
            let fileURL = photosCacheDir.appendingPathComponent(item.filename)
            guard let jpeg = try? Data(contentsOf: fileURL) else {
                pendingPhotos.removeFirst()
                choreProofStates[item.choreId] = nil
                savePendingPhotos()
                continue
            }

            let endpoint = item.isBefore
                ? "\(baseURL)/api/chores/\(item.choreId)/before-photo"
                : "\(baseURL)/api/chores/\(item.choreId)/verify-photo"
            guard let url = URL(string: endpoint) else {
                pendingPhotos.removeFirst()
                savePendingPhotos()
                continue
            }

            if !item.isBefore {
                choreProofStates[item.choreId] = .checking
            }

            var req = authorizedRequest(url: url, method: "POST", timeout: 60)
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            var payload: [String: Any] = [
                "image_base64": jpeg.base64EncodedString(),
                "mime_type": "image/jpeg",
                "client_submission_id": item.id,
            ]
            if let due = item.dueDate, !due.isEmpty {
                payload["due_date"] = due
            }
            if item.bypassTimer == true {
                payload["bypass_timer"] = true
            }
            req.httpBody = try? JSONSerialization.data(withJSONObject: payload)

            do {
                let (data, resp) = try await URLSession.shared.data(for: req)
                guard let http = resp as? HTTPURLResponse else {
                    choreProofStates[item.choreId] = .savedOnPhone(error: "Waiting for connection")
                    break
                }

                if (200...299).contains(http.statusCode) {
                    let cachedImg = UIImage(data: jpeg)
                    if item.isBefore {
                        struct Resp: Codable { let status: StatusResponse }
                        guard let decoded = try? JSONDecoder().decode(Resp.self, from: data) else {
                            choreProofStates[item.choreId] = .savedOnPhone(error: "Could not read response — tap to retry")
                            break
                        }
                        pendingPhotos.removeFirst()
                        savePendingPhotos()
                        try? FileManager.default.removeItem(at: fileURL)
                        applyServerStatus(decoded.status)
                        continue
                    }

                    // Decode BEFORE deleting queued photo so a malformed payload never loses evidence.
                    guard let decoded = try? JSONDecoder().decode(PhotoVerifyResponse.self, from: data) else {
                        choreProofStates[item.choreId] = .savedOnPhone(error: "Unexpected server reply — tap to retry")
                        break
                    }
                    pendingPhotos.removeFirst()
                    savePendingPhotos()
                    try? FileManager.default.removeItem(at: fileURL)

                    let vStatus = (decoded.verdict.status ?? (decoded.passed ? "complete" : "needs_attention")).lowercased()
                    if decoded.passed {
                        choreProofStates[item.choreId] = .verified(decoded.verdict.reason)
                        if let serverStatus = decoded.status {
                            applyServerStatus(serverStatus)
                        }
                        NotificationManager.shared.cancelFailureAlerts(for: item.choreId)
                        if passCelebration == nil {
                            triggerInlineToast(choreTitle: item.choreTitle, message: decoded.verdict.reason)
                        }
                    } else if vStatus == "unclear" {
                        // Missing view / unclear angle: distinct gentle feedback, never an invasive failure buzz.
                        choreProofStates[item.choreId] = .needsAnotherAngle(decoded.verdict.reason)
                        if let serverStatus = decoded.status {
                            applyServerStatus(serverStatus)
                        }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        activeVerdictSession = PhotoVerdictSession(
                            choreId: item.choreId,
                            choreTitle: item.choreTitle,
                            attemptId: decoded.attemptId,
                            verdictStatus: "unclear",
                            passed: false,
                            photo: cachedImg,
                            messages: [VerdictChatTurn(role: "assistant", text: decoded.verdict.reason)]
                        )
                    } else {
                        choreProofStates[item.choreId] = .oneThingLeft(decoded.verdict.reason)
                        if let serverStatus = decoded.status {
                            applyServerStatus(serverStatus)
                        }
                        NotificationManager.shared.sendInvasiveFailureAlert(
                            choreId: item.choreId,
                            choreTitle: item.choreTitle,
                            reason: decoded.verdict.reason
                        )
                        lastFailedPhotoEventId = UUID()
                        let initialText = decoded.verdict.roast.isEmpty
                            ? decoded.verdict.reason
                            : "\(decoded.verdict.reason)\n\n\(decoded.verdict.roast)"
                        activeVerdictSession = PhotoVerdictSession(
                            choreId: item.choreId,
                            choreTitle: item.choreTitle,
                            attemptId: decoded.attemptId,
                            verdictStatus: "needs_attention",
                            passed: false,
                            photo: cachedImg,
                            messages: [VerdictChatTurn(role: "assistant", text: initialText)]
                        )
                    }
                    continue
                }

                let serverMsg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String

                // Keep recoverable errors queued with visible retry: 429 rate limit (with 60s backoff), 503/5xx
                if http.statusCode == 429 {
                    nextPhotoQueueRetryAt = Date().addingTimeInterval(60)
                    choreProofStates[item.choreId] = .savedOnPhone(
                        error: "Gemini is busy — will retry in ~1 min"
                    )
                    break
                }
                if http.statusCode >= 500 {
                    choreProofStates[item.choreId] = .savedOnPhone(
                        error: serverMsg ?? "Server unavailable — saved on phone"
                    )
                    break
                }

                // 409 (cross-day stale photo) or 400 (invalid image): remove from queue and show actionable error
                pendingPhotos.removeFirst()
                savePendingPhotos()
                try? FileManager.default.removeItem(at: fileURL)
                choreProofStates[item.choreId] = .needsAnotherAngle(serverMsg ?? "Photo could not be accepted — snap a fresh photo.")
                continue
            } catch {
                // Distinguish request timeout from actual offline hiccup
                let isTimeout = (error as? URLError)?.code == .timedOut
                if !isTimeout {
                    isOffline = true
                }
                choreProofStates[item.choreId] = .savedOnPhone(
                    error: isTimeout ? "Verification timed out — saved on phone" : "Offline — will verify when reconnected"
                )
                break
            }
        }
    }

    func openVerdictChat(choreId: Int, choreTitle: String, attempt: VerificationAttempt, photo: UIImage?, dueDate: String? = nil) {
        let initialText = attempt.roast.isEmpty
            ? attempt.reason
            : "\(attempt.reason)\n\n\(attempt.roast)"
        activeVerdictSession = PhotoVerdictSession(
            choreId: choreId,
            choreTitle: choreTitle,
            attemptId: attempt.id,
            verdictStatus: attempt.verdictStatus ?? (attempt.passed == 1 ? "complete" : "needs_attention"),
            passed: attempt.passed == 1,
            photo: photo,
            dueDate: dueDate,
            advisory: false,
            messages: [VerdictChatTurn(role: "assistant", text: initialText)]
        )
    }

    func openReasonChat(chore: Chore, dueDate: String? = nil) async {
        if let attempt = chore.lastAttempt {
            let img = await fetchLastChorePhoto(choreId: chore.id)
            openVerdictChat(
                choreId: chore.id,
                choreTitle: chore.title,
                attempt: attempt,
                photo: img,
                dueDate: dueDate
            )
        } else {
            activeVerdictSession = PhotoVerdictSession(
                choreId: chore.id,
                choreTitle: chore.title,
                attemptId: nil,
                verdictStatus: "advisory",
                passed: false,
                photo: nil,
                dueDate: dueDate,
                advisory: true,
                messages: [VerdictChatTurn(
                    role: "assistant",
                    text: "What's going on with \(chore.title)? Explain the situation or attach a photo and I'll check it."
                )]
            )
        }
    }

    func replyToVerification(message: String, image: UIImage? = nil, attachments: [ChatPhotoAttachment] = []) async {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        var allAttachments = attachments
        if allAttachments.isEmpty, let img = image {
            allAttachments = [ChatPhotoAttachment(image: img, capturedAt: Date(), source: "camera")]
        }
        guard (!trimmed.isEmpty || !allAttachments.isEmpty), var session = activeVerdictSession else { return }
        guard let url = URL(string: "\(baseURL)/api/chores/\(session.choreId)/verify-reply") else { return }

        let priorHistory = session.messages.map { ["role": $0.role, "text": $0.text] }
        let count = allAttachments.count
        let displayMsg: String
        if trimmed.isEmpty {
            displayMsg = count > 1 ? "Submitted \(count) photos." : "Submitted a follow-up photo."
        } else if count > 1 {
            displayMsg = "\(trimmed) (\(count) photos)"
        } else if count == 1 {
            displayMsg = "\(trimmed) (with photo)"
        } else {
            displayMsg = trimmed
        }
        session.messages.append(
            VerdictChatTurn(
                role: "user",
                text: displayMsg,
                photo: count == 1 ? allAttachments.first?.image : nil,
                photos: count > 1 ? allAttachments.map(\.image) : []
            )
        )
        if let latestImg = allAttachments.last?.image {
            session.photo = latestImg
        }
        activeVerdictSession = session

        isSendingVerdictReply = true
        defer { isSendingVerdictReply = false }

        var req = authorizedRequest(url: url, method: "POST", timeout: 75)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var payload: [String: Any] = [
            "message": trimmed,
            "history": priorHistory,
        ]
        if let aid = session.attemptId {
            payload["attempt_id"] = aid
        }
        if let due = session.dueDate, !due.isEmpty {
            payload["due_date"] = due
        }
        if !allAttachments.isEmpty {
            var encodedImages: [[String: Any]] = []
            for att in allAttachments.prefix(6) {
                if let jpeg = resizedJPEG(att.image, maxDimension: 1280, quality: 0.76) {
                    var item: [String: Any] = [
                        "image_base64": jpeg.base64EncodedString(),
                        "mime_type": "image/jpeg",
                        "source": att.source,
                    ]
                    if let iso = att.isoTimestamp {
                        item["captured_at"] = iso
                    }
                    encodedImages.append(item)
                }
            }
            if !encodedImages.isEmpty {
                payload["images"] = encodedImages
            }
        }
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                let serverMsg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
                var updated = activeVerdictSession ?? session
                updated.messages.append(VerdictChatTurn(role: "assistant", text: serverMsg ?? "Couldn't reach Gemini right now (HTTP \(http.statusCode)). Try again in a moment."))
                activeVerdictSession = updated
                return
            }
            let decoded = try JSONDecoder().decode(PhotoVerifyResponse.self, from: data)
            let vStatus = (decoded.verdict.status ?? (decoded.passed ? "complete" : "needs_attention")).lowercased()
            let isAdvisory = decoded.advisory == true || vStatus == "advisory"
            if let serverStatus = decoded.status {
                applyServerStatus(serverStatus)
            }
            let replyText = decoded.verdict.roast.isEmpty
                ? decoded.verdict.reason
                : "\(decoded.verdict.reason)\n\n\(decoded.verdict.roast)"
            var updated = activeVerdictSession ?? session
            if decoded.passed {
                choreProofStates[session.choreId] = .verified(decoded.verdict.reason)
                NotificationManager.shared.cancelFailureAlerts(for: session.choreId)
                updated.attemptId = decoded.attemptId ?? updated.attemptId
                updated.passed = true
                updated.advisory = false
                updated.verdictStatus = "complete"
                updated.messages.append(VerdictChatTurn(role: "assistant", text: decoded.verdict.reason))
                activeVerdictSession = updated
                if passCelebration == nil {
                    triggerInlineToast(choreTitle: session.choreTitle, message: decoded.verdict.reason)
                }
                return
            }
            if isAdvisory {
                updated.attemptId = decoded.attemptId ?? updated.attemptId
                updated.verdictStatus = "advisory"
                updated.advisory = true
                updated.messages.append(VerdictChatTurn(role: "assistant", text: decoded.verdict.reason))
                activeVerdictSession = updated
                return
            }
            choreProofStates[session.choreId] = vStatus == "unclear"
                ? .needsAnotherAngle(decoded.verdict.reason)
                : .oneThingLeft(decoded.verdict.reason)
            updated.attemptId = decoded.attemptId ?? updated.attemptId
            updated.verdictStatus = vStatus
            updated.passed = decoded.passed
            updated.advisory = false
            updated.messages.append(VerdictChatTurn(role: "assistant", text: replyText))
            activeVerdictSession = updated
        } catch {
            var updated = activeVerdictSession ?? session
            updated.messages.append(VerdictChatTurn(role: "assistant", text: "Needs a connection to reach Gemini."))
            activeVerdictSession = updated
        }
    }

    // MARK: - Shopping (Instant Local Update + Auto Sync)

    func addShoppingItem(listId: Int, name: String, category: String = "") async {
        let localItem = ShoppingItem(
            id: nextLocalId(),
            listId: listId,
            name: name,
            category: category.isEmpty ? "food" : category,
            aisle: category == "household" ? "" : "Pantry",
            checked: false,
            addedBy: "You"
        )
        if let idx = status?.shoppingLists.firstIndex(where: { $0.id == listId }) {
            status?.shoppingLists[idx].items.insert(localItem, at: 0)
            saveLocalCache()
        }
        if listId != 0 {
            await sendOrQueue(method: "POST", path: "/api/shopping/items", body: [
                "list_id": listId,
                "name": name,
                "category": category,
                "added_by": "You",
                "client_request_id": UUID().uuidString,
            ], tempLocalId: localItem.id)
        }
    }

    func toggleShoppingItem(_ itemId: Int) async {
        var desiredChecked: Bool? = nil
        if let s = status {
            for li in s.shoppingLists.indices {
                if let ii = s.shoppingLists[li].items.firstIndex(where: { $0.id == itemId }) {
                    status?.shoppingLists[li].items[ii].checked.toggle()
                    desiredChecked = status?.shoppingLists[li].items[ii].checked
                    // Auto-remove temporary/custom list locally if all items are now checked
                    if let updated = status?.shoppingLists[li], updated.isTemporary && updated.autoClear {
                        let anyUnchecked = updated.items.contains { !$0.checked }
                        if !anyUnchecked {
                            status?.shoppingLists.remove(at: li)
                        }
                    }
                    saveLocalCache()
                    break
                }
            }
            if let updatedStatus = status {
                LiveActivityManager.shared.syncStoreActivityIfActive(from: updatedStatus)
            }
        }
        if itemId != 0 {
            let body: [String: Any] = desiredChecked != nil ? ["checked": desiredChecked!] : [:]
            if itemId < 0 {
                let bData = try? JSONSerialization.data(withJSONObject: body)
                enqueueOp(method: "POST", path: "/api/shopping/items/\(itemId)/toggle", bodyData: bData)
                return
            }
            await sendOrQueue(method: "POST", path: "/api/shopping/items/\(itemId)/toggle", body: body)
        }
    }

    func deleteShoppingItem(_ itemId: Int) async {
        if let s = status {
            for li in s.shoppingLists.indices.reversed() {
                status?.shoppingLists[li].items.removeAll { $0.id == itemId }
                if let updated = status?.shoppingLists[li], updated.isTemporary && updated.items.isEmpty {
                    status?.shoppingLists.remove(at: li)
                }
            }
            saveLocalCache()
        }
        if itemId < 0 {
            enqueueOp(method: "DELETE", path: "/api/shopping/items/\(itemId)", bodyData: nil)
        } else if itemId > 0 {
            await sendOrQueue(method: "DELETE", path: "/api/shopping/items/\(itemId)", body: nil)
        }
    }

    func createTempList(name: String, firstItem: String) async {
        // Optimistically add locally right away so it NEVER disappears!
        let localListId = nextLocalId()
        let localItem = ShoppingItem(
            id: nextLocalId(), listId: localListId, name: firstItem,
            category: "household", aisle: "", checked: false, addedBy: "You"
        )
        let newList = ShoppingList(id: localListId, name: name, isTemporary: true, autoClear: true, items: [localItem])
        status?.shoppingLists.append(newList)
        saveLocalCache()

        // Try syncing immediately; if offline, queue create + item
        guard let url = URL(string: "\(baseURL)/api/shopping/lists") else { return }
        var req = authorizedRequest(url: url, method: "POST", timeout: 10)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["name": name, "auto_clear": true])
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let serverListId = obj["id"] as? Int {
                await sendOrQueue(method: "POST", path: "/api/shopping/items", body: [
                    "list_id": serverListId,
                    "name": firstItem,
                    "category": "household",
                    "added_by": "You",
                    "client_request_id": UUID().uuidString,
                ])
                return
            }
        } catch {
            isOffline = true
        }
    }

    func deleteTempList(_ listId: Int) async {
        status?.shoppingLists.removeAll { $0.id == listId }
        saveLocalCache()
        if listId > 0 {
            await sendOrQueue(method: "DELETE", path: "/api/shopping/lists/\(listId)", body: nil)
        }
    }

    // MARK: - To-Do (Instant Local Update + Auto Sync)

    @discardableResult
    func addTodo(
        title: String,
        dueDate: String = "",
        tier: String = "todo",
        dateMode: String = "due",
        dueTime: String = "",
        priority: String = "normal",
        notes: String = "",
        sharedWithLocalValue08X: Bool = false,
        parseNatural: Bool = true,
        durationMinutes: Int = 0
    ) async -> MutationResult {
        let local = TodoItem(
            id: nextLocalId(),
            title: title,
            notes: notes,
            dueDate: dueDate,
            tier: tier,
            dateMode: dateMode,
            dueTime: dueTime,
            priority: priority,
            dueAt: nil,
            storeTag: nil,
            durationMinutes: durationMinutes > 0 ? durationMinutes : nil,
            sharedWithLocalValue08X: sharedWithLocalValue08X,
            done: false
        )
        var list = status?.todos ?? []
        list.append(local)
        status?.todos = list
        saveLocalCache()
        var body: [String: Any] = [
            "title": title,
            "notes": notes,
            "due_date": dueDate,
            "tier": tier,
            "date_mode": dateMode,
            "due_time": dueTime,
            "priority": priority,
            "shared_with_LocalValue09X": sharedWithLocalValue08X,
            "parse_natural": parseNatural,
            "client_request_id": UUID().uuidString,
        ]
        if durationMinutes > 0 { body["duration_minutes"] = durationMinutes }
        let res = await sendOrQueue(method: "POST", path: "/api/todos", body: body, tempLocalId: local.id)
        if case .failed = res {
            status?.todos?.removeAll { $0.id == local.id }
            saveLocalCache()
            return res
        }
        NotificationManager.shared.scheduleLifePriorityReminders(
            title: title,
            priority: priority,
            dueDate: dueDate,
            dueTime: dueTime
        )
        if res == .synced {
            await refresh()
        } else if res == .queuedOffline {
            showTransientBanner("Saved offline — will sync")
        }
        return res
    }

    func updateTodoDue(_ id: Int, dueDate: String) async {
        if let idx = status?.todos?.firstIndex(where: { $0.id == id }) {
            let old = status!.todos![idx]
            status?.todos?[idx] = TodoItem(id: old.id, title: old.title, notes: old.notes, dueDate: dueDate, tier: old.tier, dateMode: old.dateMode, dueTime: old.dueTime, priority: old.priority, dueAt: old.dueAt, storeTag: old.storeTag, done: old.done)
            saveLocalCache()
        }
        if id != 0 {
            await sendOrQueue(method: "PUT", path: "/api/todos/\(id)", body: ["due_date": dueDate])
        }
    }

    func createShoppingList(name: String, autoClear: Bool = false) async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        await sendOrQueue(method: "POST", path: "/api/shopping/lists", body: [
            "name": trimmed,
            "auto_clear": autoClear,
        ])
        await refresh()
    }

    func combineShoppingLists(listIds: [Int], groupName: String) async {
        await sendOrQueue(method: "POST", path: "/api/shopping/lists/combine", body: [
            "list_ids": listIds,
            "group_name": groupName,
        ])
        await refresh()
    }

    func uncombineShoppingLists(groupName: String) async {
        await sendOrQueue(method: "POST", path: "/api/shopping/lists/uncombine", body: [
            "group_name": groupName,
        ])
        await refresh()
    }

    func moveShoppingItem(itemId: Int, toListId: Int) async {
        await sendOrQueue(method: "POST", path: "/api/shopping/items/\(itemId)/move", body: [
            "target_list_id": toListId,
        ])
        await refresh()
    }

    func storeArrivalSummary(for storeName: String) -> String? {
        guard let s = status else { return nil }
        return StoreMatcher.match(storeName: storeName, in: s).summaryBody
    }

    func toggleTodo(_ id: Int) async {
        var desiredDone: Bool? = nil
        let nowFmt = DateFormatter()
        nowFmt.calendar = Calendar.current
        nowFmt.timeZone = TimeZone.current
        nowFmt.locale = Locale(identifier: "en_US_POSIX")
        nowFmt.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        let nowISO = nowFmt.string(from: Date())
        if let idx = status?.todos?.firstIndex(where: { $0.id == id }) {
            status?.todos?[idx].done.toggle()
            desiredDone = status?.todos?[idx].done
            status?.todos?[idx].completedAt = (desiredDone == true) ? nowISO : ""
            saveLocalCache()
        }
        if id < 0 {
            var body: [String: Any] = [:]
            if let desiredDone {
                body["done"] = desiredDone
                if desiredDone { body["completed_at"] = nowISO }
            }
            let bData = try? JSONSerialization.data(withJSONObject: body)
            enqueueOp(method: "POST", path: "/api/todos/\(id)/toggle", bodyData: bData)
        } else if id > 0 {
            var body: [String: Any] = [:]
            if let desiredDone {
                body["done"] = desiredDone
                if desiredDone { body["completed_at"] = nowISO }
            }
            await sendOrQueue(method: "POST", path: "/api/todos/\(id)/toggle", body: body)
            if let rems = status?.reminders { NotificationManager.shared.syncAssistantReminders(rems) }
        }
    }

    func deleteTodo(_ id: Int) async {
        status?.todos?.removeAll { $0.id == id }
        saveLocalCache()
        if id != 0 {
            await sendOrQueue(method: "DELETE", path: "/api/todos/\(id)", body: nil)
        }
    }

    // MARK: - Recipes

    func importRecipe(url: String) async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        await sendOrQueue(method: "POST", path: "/api/recipes/import", body: ["url": url], queueIfOffline: false, timeout: 55)
    }

    func addRecipeIngredientsToGroceries(_ recipeId: Int) async {
        let res = await sendOrQueue(method: "POST", path: "/api/recipes/\(recipeId)/add-to-groceries", body: [:])
        reportMutation(res, syncedMessage: "Ingredients added to Groceries.")
    }

    func deleteRecipe(_ id: Int) async {
        status?.recipes?.removeAll { $0.id == id }
        saveLocalCache()
        await sendOrQueue(method: "DELETE", path: "/api/recipes/\(id)", body: nil)
    }

    // MARK: - Documents (Offline-Cached)

    private var docsCacheDir: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("ChoreLockDocs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func localDocumentURL(for doc: SharedDocument) -> URL {
        docsCacheDir.appendingPathComponent(doc.filename)
    }

    func isDocumentCached(_ doc: SharedDocument) -> Bool {
        FileManager.default.fileExists(atPath: localDocumentURL(for: doc).path)
    }

    func cacheDocument(_ doc: SharedDocument) async -> URL? {
        let local = localDocumentURL(for: doc)
        if FileManager.default.fileExists(atPath: local.path) { return local }
        guard let url = URL(string: "\(baseURL)/api/documents/\(doc.id)/file") else { return nil }
        do {
            let req = authorizedRequest(url: url, method: "GET", timeout: 30)
            let (data, _) = try await URLSession.shared.data(for: req)
            try data.write(to: local, options: .atomic)
            return local
        } catch {
            errorMessage = "Could not download document while offline."
            return nil
        }
    }

    func uploadDocument(fileURL: URL, title: String) async {
        let accessing = fileURL.startAccessingSecurityScopedResource()
        defer { if accessing { fileURL.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: fileURL) else {
            errorMessage = "Could not read selected file."
            return
        }
        let filename = fileURL.lastPathComponent
        let ext = fileURL.pathExtension.lowercased()
        let mime = ext == "pdf" ? "application/pdf" : (ext == "png" ? "image/png" : "image/jpeg")
        let cleanTitle = title.isEmpty ? filename : title

        // Save locally right away so it displays immediately and works offline!
        let localDoc = SharedDocument(
            id: nextLocalId(),
            title: cleanTitle,
            filename: filename,
            mimeType: mime,
            sizeBytes: data.count,
            sharedWithLocalValue08X: true,
            createdAt: ISO8601DateFormatter().string(from: Date())
        )
        try? data.write(to: localDocumentURL(for: localDoc), options: .atomic)
        var list = status?.documents ?? []
        list.insert(localDoc, at: 0)
        status?.documents = list
        saveLocalCache()

        await sendOrQueue(method: "POST", path: "/api/documents", body: [
            "title": cleanTitle,
            "filename": filename,
            "mime_type": mime,
            "data_base64": data.base64EncodedString(),
            "shared_with_LocalValue09X": true,
        ], queueIfOffline: true, timeout: 45)
    }

    func deleteDocument(_ doc: SharedDocument) async {
        try? FileManager.default.removeItem(at: localDocumentURL(for: doc))
        status?.documents?.removeAll { $0.id == doc.id }
        saveLocalCache()
        await sendOrQueue(method: "DELETE", path: "/api/documents/\(doc.id)", body: nil)
    }

    // MARK: - Spending & Income

    func addTransaction(txType: String, amount: Double, merchant: String, category: String, account: String) async {
        await sendOrQueue(method: "POST", path: "/api/finances/transactions", body: [
            "tx_type": txType, "amount": amount, "merchant": merchant,
            "category": category, "account": account,
        ])
    }

    func deleteTransaction(_ id: Int) async {
        await sendOrQueue(method: "DELETE", path: "/api/finances/transactions/\(id)", body: nil)
    }

    // MARK: - Shared Calendar Events & Quick Chore Add

    func addCalendarEvent(title: String, startIso: String, endIso: String, isAllDay: Bool, location: String, notes: String) async {
        let local = SharedCalendarEvent(
            id: nextLocalId(), title: title, startIso: startIso, endIso: endIso,
            isAllDay: isAllDay, location: location, notes: notes, isHoliday: false, addedBy: "You"
        )
        var list = status?.calendarEvents ?? []
        list.append(local)
        status?.calendarEvents = list
        saveLocalCache()
        let res = await sendOrQueue(method: "POST", path: "/api/events", body: [
            "title": title, "start_iso": startIso, "end_iso": endIso,
            "is_all_day": isAllDay, "location": location, "notes": notes, "added_by": "You",
            "client_request_id": UUID().uuidString,
        ])
        reportMutation(res, syncedMessage: "Added event")
    }

    @discardableResult
    func convertCalendarEvent(
        _ eventId: Int,
        target: String,
        title: String,
        notes: String = "",
        priority: String = "normal",
        slot: String = "PM",
        dueDate: String = "",
        dueTime: String = "",
        sharedWithLocalValue08X: Bool = false,
        keepEvent: Bool = true
    ) async -> MutationResult {
        var body: [String: Any] = [
            "target": target,
            "title": title,
            "notes": notes,
            "priority": priority,
            "slot": slot,
            "shared_with_LocalValue09X": sharedWithLocalValue08X,
            "keep_event": keepEvent,
            "client_request_id": UUID().uuidString,
        ]
        if !dueDate.isEmpty { body["due_date"] = dueDate }
        if !dueTime.isEmpty { body["due_time"] = dueTime }
        let res = await sendOrQueue(method: "POST", path: "/api/events/\(eventId)/convert", body: body)
        let syncedMsg = target == "chore" ? "Converted event to Chore" : "Converted event to Life Task"
        reportMutation(res, syncedMessage: syncedMsg)
        return res
    }

    func updateCalendarEvent(id: Int, title: String, startIso: String, endIso: String, isAllDay: Bool, location: String, notes: String) async {
        if let idx = status?.calendarEvents?.firstIndex(where: { $0.id == id }) {
            status?.calendarEvents?[idx].title = title
            status?.calendarEvents?[idx].startIso = startIso
            status?.calendarEvents?[idx].endIso = endIso
            status?.calendarEvents?[idx].isAllDay = isAllDay
            status?.calendarEvents?[idx].location = location
            status?.calendarEvents?[idx].notes = notes
            saveLocalCache()
        }
        if id > 0 {
            await sendOrQueue(method: "PUT", path: "/api/events/\(id)", body: [
                "title": title, "start_iso": startIso, "end_iso": endIso,
                "is_all_day": isAllDay, "location": location, "notes": notes,
            ])
        }
    }

    func deleteCalendarEvent(_ id: Int) async {
        status?.calendarEvents?.removeAll { $0.id == id }
        saveLocalCache()
        if id > 0 {
            await sendOrQueue(method: "DELETE", path: "/api/events/\(id)", body: nil)
        }
    }

    @discardableResult
    func addChoreQuick(
        title: String,
        dueDate: String = "",
        dueTime: String = "",
        requirePhoto: Bool = false,
        note: String = "",
        isUrgent: Bool = false,
        scheduleType: String = "once",
        scheduleDays: String = "",
        durationMinutes: Int = 0
    ) async -> MutationResult {
        var body: [String: Any] = [
            "title": title,
            "client_request_id": UUID().uuidString,
            "schedule_type": scheduleType,
            "scheduled_date": scheduleType == "once" ? "" : dueDate,
            "once_date": scheduleType == "once" ? (dueDate.isEmpty ? (status?.today ?? "") : dueDate) : "",
            "schedule_days": scheduleDays,
            "due_time": dueTime,
            "require_photo": requirePhoto,
            "is_urgent": isUrgent,
        ]
        if durationMinutes > 0 { body["duration_minutes"] = durationMinutes }
        if !note.isEmpty {
            body["description"] = note
        }
        let res = await sendOrQueue(method: "POST", path: "/api/chores", body: body)
        reportMutation(res, syncedMessage: "Added chore")
        return res
    }

    // MARK: - Journal, Planner & Sweep Timer

    func saveJournal(mood: Int, content: String, entryDate: String? = nil) async {
        let words = content.split { $0.isWhitespace }.count
        let targetDate = (entryDate?.isEmpty == false) ? entryDate! : (status?.today ?? localToday)
        if targetDate == (status?.today ?? localToday) {
            status?.journal.today = JournalEntry(date: targetDate, mood: mood, content: content, wordCount: words)
            saveLocalCache()
        }
        let body = PendingOp.journalBody(mood: mood, content: content, date: targetDate)
        let res = await sendOrQueue(method: "POST", path: "/api/journal", body: body)
        reportMutation(
            res,
            syncedMessage: words >= 30 ? "Journal saved (\(words) words)" : "Draft saved (\(words)/30 words)"
        )
    }

    func startSweep() async -> String? {
        guard let url = URL(string: "\(baseURL)/api/sweep/start") else { return "Invalid server URL" }
        var req = authorizedRequest(url: url, method: "POST", timeout: 15)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: [
            "request_id": UUID().uuidString,
            "day": localToday,
        ])
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return "No response" }
            if !(200...299).contains(http.statusCode) {
                let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
                return msg ?? "Could not start sweep (HTTP \(http.statusCode))"
            }
            struct SweepResp: Codable { let status: StatusResponse }
            let decoded = try JSONDecoder().decode(SweepResp.self, from: data)
            applyServerStatus(decoded.status)
            if let until = decoded.status.score?.sweepUntil {
                let rem = TimeInterval(until) - Date().timeIntervalSince1970
                if rem > 5 {
                    NotificationManager.shared.scheduleSweepDoneTimer(seconds: rem)
                }
            }
            return nil
        } catch {
            return "Needs a server connection to start sweep."
        }
    }

    func planTask(_ payload: [String: Any]) async -> String? {
        guard let url = URL(string: "\(baseURL)/api/plan") else { return "Invalid server URL" }
        var req = authorizedRequest(url: url, method: "POST", timeout: 15)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return "No response" }
            if !(200...299).contains(http.statusCode) {
                let msg = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
                return msg ?? "Could not save schedule (HTTP \(http.statusCode))"
            }
            struct PlanResp: Codable { let status: StatusResponse }
            let decoded = try JSONDecoder().decode(PlanResp.self, from: data)
            applyServerStatus(decoded.status)
            return nil
        } catch {
            return "Needs a connection to update schedule."
        }
    }

    func applySuggestedWeek() async -> String? {
        await planTask(["action": "apply_suggested_week"])
    }

    func scheduleMaintenanceTwoDate(choreId: Int, dueDate: String? = nil, plannedDate: String? = nil) async {
        var body: [String: Any] = [:]
        if let dueDate, !dueDate.isEmpty { body["scheduled_date"] = dueDate }
        if let plannedDate { body["planned_date"] = plannedDate }
        await sendOrQueue(method: "POST", path: "/api/chores/\(choreId)/schedule-maintenance", body: body)
    }

    func triageItem(_ itemId: Int, category: String) async {
        await sendOrQueue(method: "POST", path: "/api/triage/item/\(itemId)", body: ["category": category])
    }

    func triageChore(_ choreId: Int, scheduleType: String, dueTime: String = "12:00", requirePhoto: Bool = false, weekday: Int? = nil, onceDate: String? = nil, dateMode: String = "start") async {
        var body: [String: Any] = [
            "schedule_type": scheduleType,
            "due_time": dueTime,
            "require_photo": requirePhoto,
            "date_mode": dateMode,
        ]
        if let weekday {
            body["weekday"] = weekday
            body["schedule_days"] = String(weekday)
        }
        if let onceDate, !onceDate.isEmpty {
            body["once_date"] = onceDate
        }
        await sendOrQueue(method: "POST", path: "/api/triage/chore/\(choreId)", body: body)
    }

    func scheduleMaintenance(_ chore: Chore, date: Date) async {
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        let iso = fmt.string(from: date)
        NotificationManager.shared.scheduleMaintenanceAlerts(choreId: chore.id, choreTitle: chore.title, dueDate: date)
        let res = await sendOrQueue(method: "POST", path: "/api/chores/\(chore.id)/schedule-maintenance", body: [
            "scheduled_date": iso,
        ])
        reportMutation(res, syncedMessage: "Scheduled \(chore.title) for \(iso) (+ calendar & reminders)")
    }

    func addMaintenanceChore(title: String, section: String, date: Date) async {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        let iso = fmt.string(from: date)
        let res = await sendOrQueue(method: "POST", path: "/api/maintenance", body: [
            "title": trimmed,
            "section": section,
            "scheduled_date": iso,
        ])
        if res.didSucceedOrQueue {
            if let created = status?.chores.last(where: { $0.title.lowercased() == trimmed.lowercased() }) {
                NotificationManager.shared.scheduleMaintenanceAlerts(choreId: created.id, choreTitle: created.title, dueDate: date)
            } else {
                NotificationManager.shared.scheduleMaintenanceAlerts(choreId: abs(trimmed.hashValue % 100000), choreTitle: trimmed, dueDate: date)
            }
        }
        reportMutation(res, syncedMessage: "Added \(trimmed) to Maintenance + Calendar + Reminders!")
    }

    // MARK: - v3 Kitchen Check, Move, and Appearance Helpers

    func updateKitchenCheck(photos: [String: UIImage], sink: String?, dishwasher: String?,
                            explanation: String?) async -> Bool {
        guard !isCheckingKitchenPhoto else { return false }
        kitchenUploadError = nil
        isCheckingKitchenPhoto = true
        defer { isCheckingKitchenPhoto = false }
        var body: [String: Any] = ["date": Self.localTodayString()]
        if let sink { body["sink_state"] = sink }
        if let dishwasher { body["dishwasher_state"] = dishwasher }
        if let explanation { body["explanation"] = explanation }
        var images = [String: String]()
        for (kind, image) in photos {
            guard let jpeg = resizedJPEG(image, maxDimension: 1280, quality: 0.78) else {
                kitchenUploadError = "Could not encode photo. Please retake it."
                return false
            }
            images[kind] = jpeg.base64EncodedString()
        }
        body["photos"] = images
        let result = await sendOrQueue(method: "POST", path: "/api/kitchen-check", body: body,
                                       queueIfOffline: images.isEmpty, timeout: 90)
        switch result {
        case .failed(let message):
            kitchenUploadError = message
            return false
        case .queuedOffline:
            return true
        case .synced:
            if status?.pacing.arrivalCheckNeeded != true {
                NotificationManager.shared.cancelArrivalKitchenPesters()
            }
            if status?.kitchenCheck?.bothVerifiedOk == true {
                triggerInlineToast(choreTitle: "Dishes & Sink", message: "Kitchen check complete")
            } else if let check = status?.kitchenCheck {
                lastKitchenAcceptedImage = check.sinkOk == true ? photos["sink"] : photos["dishwasher"]
            }
            return true
        }
    }

    func moveChore(_ choreId: Int, to target: String, intervalDays: Int = 30) async {
        await sendOrQueue(method: "POST", path: "/api/chores/\(choreId)/move", body: [
            "target": target,
            "interval_days": intervalDays,
        ])
    }

    func deleteChore(_ choreId: Int) async {
        await sendOrQueue(method: "DELETE", path: "/api/chores/\(choreId)", body: nil)
    }

    func performUndoDelete() {
        undoCommitTask?.cancel()
        undoCommitTask = nil
        undoRestoreHandler?()
        undoRestoreHandler = nil
        undoBannerMessage = nil
    }

    private func scheduleUndoableDelete(label: String, restore: @escaping () -> Void, commit: @escaping () async -> Void) {
        undoCommitTask?.cancel()
        undoRestoreHandler = restore
        undoBannerMessage = "Deleted \(label)"
        undoCommitTask = Task {
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            guard !Task.isCancelled else { return }
            self.undoBannerMessage = nil
            self.undoRestoreHandler = nil
            await commit()
        }
    }

    func deleteChoreWithUndo(_ chore: Chore) {
        guard let idx = status?.chores.firstIndex(where: { $0.id == chore.id }) else {
            Task { await deleteChore(chore.id) }
            return
        }
        status?.chores.remove(at: idx)
        saveLocalCache()
        scheduleUndoableDelete(label: "\"\(chore.title)\"") {
            let insertIdx = min(idx, self.status?.chores.count ?? 0)
            self.status?.chores.insert(chore, at: insertIdx)
            self.saveLocalCache()
        } commit: {
            await self.deleteChore(chore.id)
        }
    }

    func deleteTodoWithUndo(_ item: TodoItem) {
        guard let idx = status?.todos?.firstIndex(where: { $0.id == item.id }) else {
            Task { await deleteTodo(item.id) }
            return
        }
        status?.todos?.remove(at: idx)
        saveLocalCache()
        scheduleUndoableDelete(label: "\"\(item.title)\"") {
            let insertIdx = min(idx, self.status?.todos?.count ?? 0)
            self.status?.todos?.insert(item, at: insertIdx)
            self.saveLocalCache()
        } commit: {
            await self.deleteTodo(item.id)
        }
    }

    func deleteLocalValue08XTaskWithUndo(_ task: LocalValue08XTask) {
        guard let idx = status?.LocalValue09XTasks?.firstIndex(where: { $0.id == task.id }) else {
            Task { await deleteLocalValue08XTask(task) }
            return
        }
        status?.LocalValue09XTasks?.remove(at: idx)
        saveLocalCache()
        scheduleUndoableDelete(label: "\"\(task.title)\"") {
            let insertIdx = min(idx, self.status?.LocalValue09XTasks?.count ?? 0)
            self.status?.LocalValue09XTasks?.insert(task, at: insertIdx)
            self.saveLocalCache()
        } commit: {
            await self.deleteLocalValue08XTask(task)
        }
    }

    func flagChore(_ choreId: Int) async {
        if let idx = status?.chores.firstIndex(where: { $0.id == choreId }) {
            status?.chores[idx].isUrgent = !(status?.chores[idx].isUrgent ?? false)
            saveLocalCache()
        }
        await sendOrQueue(method: "POST", path: "/api/chores/\(choreId)/flag", body: [:])
    }

    func duplicateChore(_ choreId: Int) async {
        await sendOrQueue(method: "POST", path: "/api/chores/\(choreId)/duplicate", body: [:])
        await refresh()
    }

    func updateChoreInline(_ choreId: Int, title: String, note: String, points: Int, requirePhoto: Bool) async {
        await sendOrQueue(method: "POST", path: "/api/chores/\(choreId)/update", body: [
            "title": title,
            "note": note,
            "points": max(0, points),
            "require_photo": requirePhoto,
        ])
        await refresh()
    }

    func quickRescheduleChore(_ chore: Chore, daysFromNow: Int) async {
        let cal = Calendar.current
        guard let target = cal.date(byAdding: .day, value: daysFromNow, to: Date()) else { return }
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        let iso = fmt.string(from: target)
        _ = await rescheduleChore(chore, targetDate: iso)
    }

    func duplicateTodo(_ todoId: Int) async {
        await sendOrQueue(method: "POST", path: "/api/todos/\(todoId)/duplicate", body: [:])
        await refresh()
    }

    func flagLocalValue08XTask(_ task: LocalValue08XTask) async {
        if let idx = status?.LocalValue09XTasks?.firstIndex(where: { $0.id == task.id }) {
            status?.LocalValue09XTasks?[idx].isUrgent.toggle()
            saveLocalCache()
        }
        await sendOrQueue(method: "POST", path: "/api/LocalValue09X-tasks/\(task.id)/flag", body: [:])
    }

    func duplicateLocalValue08XTask(_ task: LocalValue08XTask) async {
        await sendOrQueue(method: "POST", path: "/api/LocalValue09X-tasks/\(task.id)/duplicate", body: [:])
        await refresh()
    }

    func updateLocalValue08XTask(_ task: LocalValue08XTask, title: String, notes: String, dueDate: String, isUrgent: Bool) async {
        await sendOrQueue(method: "POST", path: "/api/LocalValue09X-tasks/\(task.id)/update", body: [
            "title": title,
            "notes": notes,
            "due_date": dueDate,
            "is_urgent": isUrgent,
        ])
        await refresh()
    }

    func moveTodoToChore(_ todoId: Int, to target: String = "weekly") async {
        await sendOrQueue(method: "POST", path: "/api/todos/\(todoId)/move-to-chore", body: [
            "target": target,
        ])
    }

    func moveChoreToLife(_ choreId: Int, deleteChore: Bool = true) async {
        await sendOrQueue(method: "POST", path: "/api/chores/\(choreId)/move-to-life", body: [
            "delete_chore": deleteChore,
        ])
    }

    func updateShoppingItem(
        _ itemId: Int,
        name: String,
        quantity: String,
        note: String,
        storeHint: String,
        aisle: String,
        category: String,
        assignedTo: String,
        listId: Int
    ) async {
        await sendOrQueue(method: "PUT", path: "/api/shopping/items/\(itemId)", body: [
            "name": name,
            "quantity": quantity,
            "note": note,
            "store_hint": storeHint,
            "aisle": aisle,
            "category": category,
            "assigned_to": assignedTo,
            "list_id": listId,
        ])
    }

    func addShoppingItemRich(
        listId: Int,
        name: String,
        category: String = "",
        aisle: String = "",
        quantity: String = "",
        note: String = "",
        storeHint: String = "",
        assignedTo: String = ""
    ) async {
        await sendOrQueue(method: "POST", path: "/api/shopping/items", body: [
            "list_id": listId,
            "name": name,
            "category": category,
            "aisle": aisle,
            "quantity": quantity,
            "note": note,
            "store_hint": storeHint,
            "assigned_to": assignedTo,
            "client_request_id": UUID().uuidString,
        ])
    }

    @discardableResult
    func convertShoppingItem(
        _ itemId: Int,
        target: String,
        title: String,
        store: String,
        dueDate: String,
        dueTime: String,
        slot: String,
        priority: String,
        sharedWithLocalValue08X: Bool,
        removeFromList: Bool,
        targetListId: Int? = nil
    ) async -> MutationResult {
        var body: [String: Any] = [
            "target": target,
            "title": title,
            "store": store,
            "due_date": dueDate,
            "due_time": dueTime,
            "slot": slot,
            "priority": priority,
            "shared_with_LocalValue09X": sharedWithLocalValue08X,
            "remove_from_list": removeFromList,
            "client_request_id": UUID().uuidString,
        ]
        if let targetListId, targetListId > 0 {
            body["target_list_id"] = targetListId
        }
        let res = await sendOrQueue(method: "POST", path: "/api/shopping/items/\(itemId)/convert", body: body)
        let syncedMsg = target == "chore"
            ? "Moved to Chores"
            : (target == "store_list" ? "Sent to \(store.isEmpty ? "store list" : store)" : "Created Life errand")
        reportMutation(res, syncedMessage: syncedMsg)
        return res
    }

    func clearCheckedShoppingItems(listId: Int) async {
        await sendOrQueue(method: "POST", path: "/api/shopping/lists/\(listId)/clear-checked", body: [:])
    }

    @discardableResult
    func updateTodoFull(
        _ id: Int,
        title: String,
        notes: String,
        dueDate: String,
        dueTime: String,
        priority: String,
        sharedWithLocalValue08X: Bool
    ) async -> MutationResult {
        return await sendOrQueue(method: "PUT", path: "/api/todos/\(id)", body: [
            "title": title,
            "notes": notes,
            "due_date": dueDate,
            "due_time": dueTime,
            "priority": priority,
            "shared_with_LocalValue09X": sharedWithLocalValue08X,
        ])
    }

    @discardableResult
    func snoozeTodo(_ id: Int, preset: String) async -> MutationResult {
        if preset == "weekend" {
            let date = UniversalAddTaskSheet.smartWeekendDate(from: Date())
            let iso = Self.localTodayString(date)
            let result = await sendOrQueue(method: "PUT", path: "/api/todos/\(id)", body: ["due_date": iso])
            reportMutation(result, syncedMessage: "Snoozed to \(iso)")
            return result
        }
        let res = await sendOrQueue(method: "POST", path: "/api/todos/\(id)/snooze", body: ["preset": preset])
        reportMutation(res, syncedMessage: "Snoozed to \(preset.replacingOccurrences(of: "_", with: " "))")
        return res
    }

    func addTodoSubtask(_ todoId: Int, title: String) async {
        await sendOrQueue(method: "POST", path: "/api/todos/\(todoId)/subtasks", body: [
            "title": title,
            "client_request_id": UUID().uuidString,
        ])
    }

    func toggleTodoSubtask(_ subtaskId: Int) async {
        await sendOrQueue(method: "POST", path: "/api/todo-subtasks/\(subtaskId)/toggle", body: [:])
    }

    func deleteTodoSubtask(_ subtaskId: Int) async {
        await sendOrQueue(method: "DELETE", path: "/api/todo-subtasks/\(subtaskId)", body: nil)
    }

    func addSelectedRecipeIngredientsToGroceries(_ recipeId: Int, ingredients: [String], listId: Int? = nil) async {
        var body: [String: Any] = ["selected_ingredients": ingredients]
        if let listId, listId > 0 { body["list_id"] = listId }
        let res = await sendOrQueue(method: "POST", path: "/api/recipes/\(recipeId)/add-to-groceries", body: body)
        reportMutation(res, syncedMessage: "Added \(ingredients.count) ingredient\(ingredients.count == 1 ? "" : "s") to shopping")
    }

    func updateRecipe(_ recipeId: Int, title: String, servings: String, prepTime: String, ingredients: [String], steps: [String]) async {
        await sendOrQueue(method: "PUT", path: "/api/recipes/\(recipeId)", body: [
            "title": title,
            "servings": servings,
            "prep_time": prepTime,
            "ingredients": ingredients,
            "steps": steps,
        ])
    }

    func updateDocument(_ docId: Int, title: String, sharedWithLocalValue08X: Bool) async {
        await sendOrQueue(method: "PUT", path: "/api/documents/\(docId)", body: [
            "title": title,
            "shared_with_LocalValue09X": sharedWithLocalValue08X,
        ])
    }

    func updateTransaction(_ txId: Int, txType: String, amount: Double, merchant: String, category: String, account: String, txDate: String, notes: String) async {
        await sendOrQueue(method: "PUT", path: "/api/finances/transactions/\(txId)", body: [
            "tx_type": txType,
            "amount": amount,
            "merchant": merchant,
            "category": category,
            "account": account,
            "tx_date": txDate,
            "notes": notes,
        ])
    }

    func updateAppearanceSettings(accentTheme: String, appearanceMode: String) async {
        UserDefaults.standard.set(accentTheme, forKey: "chorelock_accent_theme")
        UserDefaults.standard.set(appearanceMode, forKey: "chorelock_appearance_mode")
        await sendOrQueue(method: "PUT", path: "/api/settings", body: [
            "accent_theme": accentTheme,
            "appearance_mode": appearanceMode,
        ])
    }

    // MARK: - Shopping Move/Copy (+ Inline New List) & Ask ChoreLock Assistant API

    func moveShoppingItemToNewList(itemId: Int, newListName: String) async {
        let trimmed = newListName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let res = await sendOrQueue(
            method: "POST",
            path: "/api/shopping/items/\(itemId)/move",
            body: ["new_list_name": trimmed]
        )
        reportMutation(res, syncedMessage: "Moved to \(trimmed)")
    }

    func copyShoppingItem(itemId: Int, toListId: Int, listName: String) async {
        let res = await sendOrQueue(
            method: "POST",
            path: "/api/shopping/items/\(itemId)/copy",
            body: ["target_list_id": toListId]
        )
        reportMutation(res, syncedMessage: "Added to \(listName)")
    }

    func copyShoppingItemToNewList(itemId: Int, newListName: String) async {
        let trimmed = newListName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let res = await sendOrQueue(
            method: "POST",
            path: "/api/shopping/items/\(itemId)/copy",
            body: ["new_list_name": trimmed]
        )
        reportMutation(res, syncedMessage: "Added to \(trimmed)")
    }

    func createAssistantPlan(text: String, context: AssistantContext?) async -> (AssistantPlanResponse?, String?) {
        guard let url = URL(string: "\(baseURL)/api/assistant/plan") else {
            return (nil, "Invalid server URL.")
        }
        var body: [String: Any] = [
            "client_request_id": UUID().uuidString,
            "text": text,
            "timezone": TimeZone.current.identifier,
        ]
        if let ctxPayload = context?.toPayload() {
            body["context"] = ctxPayload
        }
        return await postAssistantPlanRequest(url: url, body: body)
    }

    func editAssistantPlan(planId: String, revision: Int, signature: String, edits: [[String: Any]]) async -> (AssistantPlanResponse?, String?) {
        guard let url = URL(string: "\(baseURL)/api/assistant/plan") else {
            return (nil, "Invalid server URL.")
        }
        let body: [String: Any] = [
            "plan_id": planId,
            "revision": revision,
            "signature": signature,
            "edits": edits,
        ]
        return await postAssistantPlanRequest(url: url, body: body)
    }

    private func postAssistantPlanRequest(url: URL, body: [String: Any]) async -> (AssistantPlanResponse?, String?) {
        var req = authorizedRequest(url: url, method: "POST", timeout: 45)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return (nil, "No response from server.") }
            if (200...299).contains(http.statusCode) {
                let decoded = try JSONDecoder().decode(AssistantPlanResponse.self, from: data)
                return (decoded, nil)
            }
            let err = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            return (nil, err ?? "Assistant request failed (HTTP \(http.statusCode)).")
        } catch {
            return (nil, error.localizedDescription)
        }
    }

    func executeAssistantPlan(planId: String, revision: Int, signature: String, clientRequestId: String) async -> (AssistantExecuteResponse?, String?) {
        guard let url = URL(string: "\(baseURL)/api/assistant/execute") else {
            return (nil, "Invalid server URL.")
        }
        let body: [String: Any] = [
            "plan_id": planId,
            "revision": revision,
            "signature": signature,
            "client_request_id": clientRequestId,
        ]
        var req = authorizedRequest(url: url, method: "POST", timeout: 20)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return (nil, "No response from server.") }
            if (200...299).contains(http.statusCode) {
                let decoded = try JSONDecoder().decode(AssistantExecuteResponse.self, from: data)
                if let st = decoded.status {
                    status = st
                    saveLocalCache()
                    NotificationManager.shared.syncAssistantReminders(st.reminders ?? [])
                }
                showTransientBanner("Plan applied")
                return (decoded, nil)
            }
            let err = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            return (nil, err ?? "Execution failed (HTTP \(http.statusCode)).")
        } catch {
            return (nil, error.localizedDescription)
        }
    }

    func undoAssistantExecution(_ executionId: String) async -> (ok: Bool, skippedConflicts: Int) {
        guard let url = URL(string: "\(baseURL)/api/assistant/undo") else {
            return (false, 0)
        }
        var req = authorizedRequest(url: url, method: "POST", timeout: 20)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["execution_id": executionId])
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
                return (false, 0)
            }
            var skippedCount = 0
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                if let conflicts = json["skipped_conflicts"] as? [[String: Any]] {
                    skippedCount = conflicts.count
                } else if let conflicts = json["skipped_conflicts"] as? [Any] {
                    skippedCount = conflicts.count
                }
                if let statusObj = json["status"],
                   JSONSerialization.isValidJSONObject(statusObj),
                   let statusData = try? JSONSerialization.data(withJSONObject: statusObj),
                   let decoded = try? JSONDecoder().decode(StatusResponse.self, from: statusData) {
                    status = decoded
                    saveLocalCache()
                }
            }
            if let rems = status?.reminders {
                NotificationManager.shared.syncAssistantReminders(rems)
            }
            showTransientBanner(skippedCount > 0 ? "Undone (\(skippedCount) skipped)" : "Changes undone")
            return (true, skippedCount)
        } catch {
            return (false, 0)
        }
    }

    func stopServerReminder(_ reminderId: Int) async {
        let res = await sendOrQueue(method: "POST", path: "/api/reminders/\(reminderId)/stop", body: [:])
        if let rems = status?.reminders {
            NotificationManager.shared.syncAssistantReminders(rems)
        }
        reportMutation(res, syncedMessage: "Reminders stopped")
    }

    func snoozeTardy(kind: String, id: Int, title: String, preset: String) async {
        // Optimistically remove from visible tardy list immediately
        status?.tardyItems?.removeAll { $0.kind == kind && $0.id == id }
        saveLocalCache()
        NotificationManager.shared.scheduleSnoozeFollowUp(kind: kind, id: id, title: title, preset: preset)
        let res = await sendOrQueue(
            method: "POST",
            path: "/api/tardy/snooze",
            body: ["kind": kind, "id": id, "preset": preset]
        )
        let label = preset == "3h" ? "3 hours" : (preset == "until_8am" ? "8:00 AM" : "1 hour")
        reportMutation(res, syncedMessage: "Snoozed until \(label)")
        if let s = status {
            let isDelayed = s.presenceState?.code == "delayed"
            let isManualHome = s.presenceState?.isManualHome == true
            let homeTriggered = !isDelayed && (isManualHome || (LocationGeofenceManager.shared.hasCurrentHomeWiFi
                && s.pacing.homeWiFiConfirmed == true))
            NotificationManager.shared.syncTardyEscalationNotifications(
                items: s.tardyItems ?? [],
                isAtHome: homeTriggered,
                remainingEssentials: remainingEssentialCount(for: s)
            )
        }
    }

    // MARK: - Network Helper with Offline Queueing

    private func showTransientBanner(_ message: String) {
        infoBanner = message
        bannerDismissTask?.cancel()
        bannerDismissTask = Task {
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard !Task.isCancelled else { return }
            if infoBanner == message {
                infoBanner = nil
            }
        }
    }

    private func reportMutation(
        _ result: MutationResult,
        syncedMessage: String,
        offlineMessage: String = "Saved offline — will sync"
    ) {
        switch result {
        case .synced:
            showTransientBanner(syncedMessage)
        case .queuedOffline:
            showTransientBanner(offlineMessage)
        case .failed(let err):
            errorMessage = err
        }
    }

    @discardableResult
    private func sendOrQueue(
        method: String,
        path: String,
        body: [String: Any]?,
        queueIfOffline: Bool = true,
        timeout: TimeInterval = 12,
        tempLocalId: Int? = nil
    ) async -> MutationResult {
        let bodyData = body.flatMap { try? JSONSerialization.data(withJSONObject: $0) }
        if path.contains("/-"), queueIfOffline {
            enqueueOp(method: method, path: path, bodyData: bodyData, tempLocalId: tempLocalId)
            return .queuedOffline
        }
        guard let url = URL(string: "\(baseURL)\(path)") else {
            let err = "Invalid server URL."
            errorMessage = err
            return .failed(err)
        }
        var req = authorizedRequest(url: url, method: method, timeout: timeout)
        if let bodyData {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = bodyData
        }
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                let err = "No response from server."
                errorMessage = err
                return .failed(err)
            }
            if (200...299).contains(http.statusCode) {
                if let temp = tempLocalId,
                   let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                   let id = obj["id"] as? Int, id > 0 {
                    resolve(temp, to: id)
                    if !pendingOps.isEmpty { savePendingOps() }
                }
                if let decoded = try? JSONDecoder().decode(StatusWrapper.self, from: data) {
                    status = decoded.status
                    applyOptimisticPhotoStates()
                    saveLocalCache()
                    LiveActivityManager.shared.syncDailyActivity(from: decoded.status)
                    LiveActivityManager.shared.syncStoreActivityIfActive(from: decoded.status)
                }
                isOffline = false
                errorMessage = nil
                return .synced
            }
            let serverErr = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            let err = serverErr ?? "Request failed (HTTP \(http.statusCode))."
            errorMessage = err
            return .failed(err)
        } catch {
            isOffline = true
            if queueIfOffline {
                enqueueOp(method: method, path: path, bodyData: bodyData, tempLocalId: tempLocalId)
                return .queuedOffline
            } else {
                let err = "Needs a connection for that action."
                errorMessage = err
                return .failed(err)
            }
        }
    }

    private func resizedJPEG(_ image: UIImage, maxDimension: CGFloat, quality: CGFloat) -> Data? {
        let longest = max(image.size.width, image.size.height)
        if longest <= maxDimension { return image.jpegData(compressionQuality: quality) }
        let scale = maxDimension / longest
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
            .jpegData(compressionQuality: quality)
    }
}
