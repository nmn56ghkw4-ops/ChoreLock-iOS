import AVFoundation
import Foundation
import UIKit
import UserNotifications

final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()
    static let tardyCategoryId = "CHORELOCK_TARDY_ACTIONABLE"
    static let actionSnooze1h = "SNOOZE_1H"
    static let actionSnooze3h = "SNOOZE_3H"
    static let actionSnooze8am = "SNOOZE_8AM"
    static let actionSnooze30m = "SNOOZE_30M"
    static let actionMarkDone = "MARK_DONE"
    static let actionVerifyNow = "VERIFY_NOW"

    private let ownerToken = (Bundle.main.object(forInfoDictionaryKey: "LocalOwnerToken") as? String) ?? ""
    private var audioPlayer: AVAudioPlayer?
    private var audioStopWork: DispatchWorkItem?

    private override init() {
        super.init()
    }

    private var serverBaseURL: String {
        let saved = UserDefaults.standard.string(forKey: "chorelock_server_url")
        let raw: String
        if let saved, !saved.isEmpty,
           !saved.contains("LocalValue03X"),
           !saved.contains("LocalValue02X"),
           !saved.contains("LocalValue00X") {
            raw = saved
        } else {
            raw = "https://LocalValue01X"
        }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    /// True only between 8:00 AM and 8:00 PM local time.
    func isWithinAudibleWindow(_ date: Date = Date()) -> Bool {
        let hour = Calendar.current.component(.hour, from: date)
        return hour >= 8 && hour < 20
    }

    /// Clamp a future fire date to the 8:00 AM–8:00 PM audible window.
    func clampToAudibleWindow(_ date: Date) -> Date {
        let cal = Calendar.current
        let hr = cal.component(.hour, from: date)
        if hr < 8 {
            var comps = cal.dateComponents([.year, .month, .day], from: date)
            comps.hour = 8
            comps.minute = 0
            comps.second = 0
            return cal.date(from: comps) ?? date
        }
        if hr >= 20 {
            guard let nextDay = cal.date(byAdding: .day, value: 1, to: date) else { return date }
            var comps = cal.dateComponents([.year, .month, .day], from: nextDay)
            comps.hour = 8
            comps.minute = 0
            comps.second = 0
            return cal.date(from: comps) ?? date
        }
        return date
    }

    func notificationSound(for fireDate: Date) -> UNNotificationSound? {
        isWithinAudibleWindow(fireDate) ? .default : nil
    }

    private func isLocationReminder(_ identifier: String) -> Bool {
        identifier.hasPrefix("assistant.geo.") || (identifier.hasPrefix("geo-") && !identifier.hasPrefix("geo-home"))
    }

    private func isAudibleChoreLockAlert(_ identifier: String) -> Bool {
        isLocationReminder(identifier)
            || identifier.hasPrefix("home-welcome")
            || identifier.hasPrefix("home-start-nudge-")
            || identifier.hasPrefix("home-lock-fire-")
            || identifier.hasPrefix("tardy-esc-")
            || identifier.hasPrefix("tardy-snooze-")
            || identifier.hasPrefix("evening-journal-")
            || identifier.hasPrefix("life-")
    }

    private func migratePendingNotifications(_ center: UNUserNotificationCenter) {
        let alarmIDs = ["arrival-lock-fire", "lockdown-checkpoint", "geo-home-arrived"]
            + (0..<40).map { "lockdown-nag-\($0)" }
        center.removePendingNotificationRequests(withIdentifiers: alarmIDs)
        center.getPendingNotificationRequests { pending in
            for request in pending where !alarmIDs.contains(request.identifier) {
                guard let content = request.content.mutableCopy() as? UNMutableNotificationContent else { continue }
                if self.isAudibleChoreLockAlert(request.identifier) {
                    if request.identifier.hasPrefix("geo-"), content.sound != nil {
                        content.sound = .default
                        center.add(UNNotificationRequest(identifier: request.identifier, content: content, trigger: request.trigger))
                    }
                    continue
                }
                guard content.sound != nil || content.interruptionLevel == .timeSensitive else { continue }
                content.sound = nil
                content.interruptionLevel = .active
                center.add(UNNotificationRequest(identifier: request.identifier, content: content, trigger: request.trigger))
            }
        }
    }

    /// Register notification delegate and lock-screen action buttons (Snooze 1h / 3h / Until 8 AM / Mark Done).
    func configureDelegateAndCategories() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        migratePendingNotifications(center)

        let verifyNow = UNNotificationAction(identifier: Self.actionVerifyNow, title: "Verify Now", options: [.foreground])
        let markDone = UNNotificationAction(identifier: Self.actionMarkDone, title: "Done", options: [])
        let snooze30m = UNNotificationAction(identifier: Self.actionSnooze30m, title: "Snooze 30m", options: [])

        let tardyCategory = UNNotificationCategory(
            identifier: Self.tardyCategoryId,
            actions: [verifyNow, markDone, snooze30m],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        center.setNotificationCategories([tardyCategory])
    }

    private func parseServerLocalDate(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: trimmed) { return d }
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: trimmed) { return d }
        let localFmt = DateFormatter()
        localFmt.calendar = Calendar.current
        localFmt.timeZone = TimeZone.current
        localFmt.locale = Locale(identifier: "en_US_POSIX")
        localFmt.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return localFmt.date(from: String(trimmed.prefix(19)))
    }

    func formatWeekDots(from momentum: Momentum30?, todayISO: String) -> String {
        guard let days = momentum?.days, !days.isEmpty else { return "" }
        let fmt = DateFormatter()
        fmt.calendar = Calendar(identifier: .iso8601)
        fmt.timeZone = TimeZone.current
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        let anchor = fmt.date(from: String(todayISO.prefix(10))) ?? Date()
        var isoCal = Calendar(identifier: .iso8601)
        isoCal.firstWeekday = 2
        let weekday = isoCal.component(.weekday, from: anchor)
        let daysFromMon = (weekday + 5) % 7
        guard let monday = isoCal.date(byAdding: .day, value: -daysFromMon, to: isoCal.startOfDay(for: anchor)) else {
            return ""
        }
        let byDate = Dictionary(uniqueKeysWithValues: days.map { (String($0.date.prefix(10)), $0.status.lowercased()) })
        var glyphs: [String] = []
        for offset in 0..<7 {
            guard let d = isoCal.date(byAdding: .day, value: offset, to: monday) else { continue }
            let key = fmt.string(from: d)
            let status = byDate[key] ?? ""
            switch status {
            case "full": glyphs.append("●")
            case "partial": glyphs.append("◐")
            case "off_day", "sick": glyphs.append("◌")
            default: glyphs.append("○")
            }
        }
        return glyphs.joined()
    }

    func cacheDailySummary(remainingCount: Int, doneCount: Int, weekDotsLine: String, todayISO: String) {
        let defaults = UserDefaults.standard
        defaults.set(max(0, remainingCount), forKey: "chorelock_cached_remaining_today")
        defaults.set(max(0, doneCount), forKey: "chorelock_cached_done_today")
        defaults.set(weekDotsLine, forKey: "chorelock_cached_week_dots")
        defaults.set(String(todayISO.prefix(10)), forKey: "chorelock_cached_summary_date")
    }

    private func buildDailyNudgeBody(remainingCount: Int, weekDotsLine: String) -> String {
        if remainingCount <= 0 {
            return weekDotsLine.isEmpty ? "You're all caught up today." : "All caught up · \(weekDotsLine)"
        }
        let taskWord = remainingCount == 1 ? "task" : "tasks"
        if weekDotsLine.isEmpty {
            return "\(remainingCount) \(taskWord) today."
        }
        return "\(remainingCount) \(taskWord) today · \(weekDotsLine)"
    }

    func sendWelcomeHomeNotification() {
        let defaults = UserDefaults.standard
        let sameDay = defaults.string(forKey: "chorelock_cached_summary_date") == localDayKey()
        let remaining = sameDay ? defaults.integer(forKey: "chorelock_cached_remaining_today") : -1
        let dots = sameDay ? (defaults.string(forKey: "chorelock_cached_week_dots") ?? "") : ""
        let content = UNMutableNotificationContent()
        content.title = "Welcome home"
        if remaining >= 0 {
            content.body = buildDailyNudgeBody(remainingCount: remaining, weekDotsLine: dots)
        } else {
            content.body = "Your 15-minute grace period has started."
        }
        content.sound = notificationSound(for: Date())
        content.interruptionLevel = .timeSensitive
        let center = UNUserNotificationCenter.current()
        let id = "home-welcome-\(localDayKey())"
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    func cancelHomePresenceAlerts() {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            let ids = pending.map(\.identifier).filter {
                $0.hasPrefix("home-start-nudge-") || $0.hasPrefix("home-lock-fire-")
            }
            if !ids.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: ids)
            }
        }
    }

    /// Low-pressure hourly reminders while at home until the user starts (completes any task or starts a sweep).
    /// Strictly at most once per clock hour within 8 AM–8 PM. Stops immediately once started or finished.
    func syncStartWorkNudges(
        isAtHome: Bool,
        isOffDay: Bool,
        remainingCount: Int,
        doneCount: Int,
        sweepRunning: Bool,
        weekDotsLine: String
    ) {
        let center = UNUserNotificationCenter.current()
        let shouldNudge = isAtHome && !isOffDay && remainingCount > 0 && doneCount == 0 && !sweepRunning
        if !shouldNudge {
            center.getPendingNotificationRequests { pending in
                let stale = pending.map(\.identifier).filter { $0.hasPrefix("home-start-nudge-") }
                if !stale.isEmpty {
                    center.removePendingNotificationRequests(withIdentifiers: stale)
                }
            }
            return
        }

        let todayKey = localDayKey()
        let persistedKey = "chorelock_start_nudge_ids_\(todayKey)"
        let defaults = UserDefaults.standard
        let bodyText = buildDailyNudgeBody(remainingCount: remainingCount, weekDotsLine: weekDotsLine)

        center.getPendingNotificationRequests { pending in
            let existingIds = pending.map(\.identifier).filter { $0.hasPrefix("home-start-nudge-") }
            let staleDayIds = existingIds.filter { !$0.hasPrefix("home-start-nudge-\(todayKey)-") }
            if !staleDayIds.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: staleDayIds)
            }

            let cal = Calendar.current
            let now = Date()
            let persistedIds = Set(defaults.stringArray(forKey: persistedKey) ?? [])
            let alreadyQueuedOrFired = Set(existingIds).union(persistedIds)
            var newlyPersisted = persistedIds

            for offsetHours in 1...8 {
                guard let fireDate = cal.date(byAdding: .hour, value: offsetHours, to: now) else { continue }
                guard self.localDayKey(fireDate) == todayKey, self.isWithinAudibleWindow(fireDate) else { continue }
                let hour = cal.component(.hour, from: fireDate)
                let ident = String(format: "home-start-nudge-%@-%02d", todayKey, hour)
                guard !alreadyQueuedOrFired.contains(ident) else { continue }

                let content = UNMutableNotificationContent()
                content.title = "Ready when you are"
                content.body = bodyText
                content.sound = .default
                content.interruptionLevel = .timeSensitive
                content.badge = NSNumber(value: remainingCount)
                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fireDate)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                center.add(UNNotificationRequest(identifier: ident, content: content, trigger: trigger))
                newlyPersisted.insert(ident)
            }

            if newlyPersisted.count != persistedIds.count {
                defaults.set(Array(newlyPersisted), forKey: persistedKey)
            }
        }
    }

    @MainActor
    func syncHomeLockAlert(
        locked: Bool,
        requirementsMet: Bool,
        lockAt: String?,
        message: String,
        isAtHome: Bool
    ) {
        let center = UNUserNotificationCenter.current()
        guard isAtHome, !requirementsMet, let lockAt, !lockAt.isEmpty,
              let lockDate = parseServerLocalDate(lockAt) else {
            stopAudibleAlert()
            center.getPendingNotificationRequests { pending in
                let stale = pending.map(\.identifier).filter { $0.hasPrefix("home-lock-fire-") }
                if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers: stale) }
            }
            return
        }

        let lockIdent = "home-lock-fire-\(lockAt)"
        let now = Date()
        let defaults = UserDefaults.standard
        let announcedKey = "chorelock_last_announced_home_lock"

        // Schedule a background-reliable notification when the grace period expires (even with app closed).
        if lockDate > now.addingTimeInterval(2) {
            center.getPendingNotificationRequests { pending in
                let stale = pending.map(\.identifier).filter { $0.hasPrefix("home-lock-fire-") && $0 != lockIdent }
                if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers: stale) }
                guard !pending.contains(where: { $0.identifier == lockIdent }) else { return }
                let content = UNMutableNotificationContent()
                content.title = "ChoreLock"
                content.body = message
                content.sound = self.notificationSound(for: lockDate)
                content.interruptionLevel = .timeSensitive
                let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: lockDate)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                center.add(UNNotificationRequest(identifier: lockIdent, content: content, trigger: trigger))
            }
            return
        }

        guard locked,
              UIApplication.shared.applicationState == .active,
              LocationGeofenceManager.shared.hasCurrentHomeWiFi else {
            stopAudibleAlert()
            return
        }
        guard defaults.string(forKey: announcedKey) != lockAt else { return }
        defaults.set(lockAt, forKey: announcedKey)
        center.getDeliveredNotifications { delivered in
            let alreadyShown = delivered.contains { $0.request.identifier == lockIdent }
            guard !alreadyShown else { return }
            let content = UNMutableNotificationContent()
            content.title = "ChoreLock"
            content.body = message
            content.sound = self.notificationSound(for: Date())
            content.interruptionLevel = .timeSensitive
            center.add(UNNotificationRequest(identifier: lockIdent, content: content, trigger: nil))
        }
        guard isWithinAudibleWindow(),
              let url = Bundle.main.url(forResource: "chorelock_alarm", withExtension: "wav") else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.duckOthers])
            try session.setActive(true)
            let player = try AVAudioPlayer(contentsOf: url)
            audioPlayer = player
            player.volume = 0.65
            player.play()
            let stopWork = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated { self?.stopAudibleAlert() }
            }
            audioStopWork = stopWork
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.3, execute: stopWork)
        } catch {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    @MainActor
    func stopAudibleAlert() {
        audioStopWork?.cancel()
        audioStopWork = nil
        guard let player = audioPlayer else { return }
        player.stop()
        audioPlayer = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Compute snooze target Date for '1h', '3h', or 'until_8am'.
    func snoozeDate(for preset: String, now: Date = Date()) -> Date {
        let cal = Calendar.current
        switch preset {
        case "30m":
            return clampToAudibleWindow(now.addingTimeInterval(30 * 60))
        case "3h":
            return clampToAudibleWindow(now.addingTimeInterval(3 * 3600))
        case "until_8am":
            let hr = cal.component(.hour, from: now)
            let base = hr >= 8 ? (cal.date(byAdding: .day, value: 1, to: now) ?? now) : now
            var comps = cal.dateComponents([.year, .month, .day], from: base)
            comps.hour = 8
            comps.minute = 0
            comps.second = 0
            return cal.date(from: comps) ?? now.addingTimeInterval(3600)
        default:
            return clampToAudibleWindow(now.addingTimeInterval(3600))
        }
    }

    /// Schedule a follow-up reminder when a snooze window ends (clamped inside 8 AM–8 PM).
    private func localDayKey(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.calendar = Calendar.current
        f.timeZone = TimeZone.current
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    func scheduleSnoozeFollowUp(kind: String, id: Int, title: String, preset: String) {
        let center = UNUserNotificationCenter.current()
        let todayKey = localDayKey()
        let escIds = (0..<4).map { "tardy-esc-\(todayKey)-\(kind)-\(id)-\($0)" } + ["tardy-snooze-\(kind)-\(id)"]
        center.removePendingNotificationRequests(withIdentifiers: escIds)
        center.removeDeliveredNotifications(withIdentifiers: escIds)

        let fireDate = snoozeDate(for: preset)
        let interval = max(10, fireDate.timeIntervalSinceNow)
        let content = UNMutableNotificationContent()
        content.title = "Snooze Ended · ChoreLock"
        content.body = title
        content.categoryIdentifier = Self.tardyCategoryId
        content.interruptionLevel = .timeSensitive
        content.sound = .default
        content.userInfo = [
            "kind": kind,
            "id": id,
            "title": title,
            "deepLink": kind == "chore" ? "chorelock://verify/\(id)" : "",
        ]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        center.add(UNNotificationRequest(identifier: "tardy-snooze-\(kind)-\(id)", content: content, trigger: trigger))
    }

    /// Sync live badge count + staggered 8 AM–8 PM follow-up notifications for tardy items.
    /// IDs are day-scoped and persisted so app refreshes NEVER re-queue already-fired pings.
    /// Strict home-trigger gate: zero follow-up alarms are scheduled until the home trigger fires.
    func syncTardyEscalationNotifications(items: [TardyItem], isAtHome: Bool, remainingEssentials: Int? = nil) {
        let center = UNUserNotificationCenter.current()
        let todayKey = localDayKey()
        let persistedKey = "chorelock_tardy_scheduled_ids_\(todayKey)"
        let badgeCount = max(0, remainingEssentials ?? items.count)
        center.setBadgeCount(badgeCount) { _ in }

        if !isAtHome {
            center.getPendingNotificationRequests { pending in
                let existingEscIds = pending.map(\.identifier).filter { $0.hasPrefix("tardy-esc-") }
                if !existingEscIds.isEmpty {
                    center.removePendingNotificationRequests(withIdentifiers: existingEscIds)
                }
            }
            return
        }

        center.getPendingNotificationRequests { pending in
            let existingEscIds = pending.map(\.identifier).filter { $0.hasPrefix("tardy-esc-") }
            let now = Date()
            let defaults = UserDefaults.standard
            let persistedIds = Set(defaults.stringArray(forKey: persistedKey) ?? [])

            let eligible = items.prefix(3)
            var desiredIds = Set<String>()
            var toSchedule: [(id: String, date: Date, item: TardyItem, step: Int)] = []

            let offsetsMin: [Double] = [15, 45, 90]
            for item in eligible {
                for (idx, mins) in offsetsMin.enumerated() {
                    let rawDate = now.addingTimeInterval(mins * 60)
                    let clamped = self.clampToAudibleWindow(rawDate)
                    // Avoid stacking 3 identical pings at 8:00 AM if currently after 8 PM
                    if !self.isWithinAudibleWindow(rawDate) && idx > 0 { continue }
                    let ident = "tardy-esc-\(todayKey)-\(item.kind)-\(item.id)-\(idx)"
                    desiredIds.insert(ident)
                    toSchedule.append((id: ident, date: clamped, item: item, step: idx))
                }
            }

            let stale = existingEscIds.filter { !desiredIds.contains($0) }
            if !stale.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: stale)
            }

            // Pending plus persisted IDs are treated as already queued/fired for today.
            let existingSet = Set(existingEscIds).union(persistedIds)
            for entry in toSchedule where !existingSet.contains(entry.id) {
                let content = UNMutableNotificationContent()
                content.title = entry.item.title
                content.body = entry.item.isUrgent
                    ? "Urgent · Past due"
                    : (entry.step == 0 ? "Past due" : "Still waiting")
                content.categoryIdentifier = Self.tardyCategoryId
                content.interruptionLevel = .timeSensitive
                content.sound = .default
                content.badge = NSNumber(value: badgeCount)
                content.userInfo = [
                    "kind": entry.item.kind,
                    "id": entry.item.id,
                    "title": entry.item.title,
                    "deepLink": entry.item.kind == "chore" ? "chorelock://verify/\(entry.item.id)" : "",
                ]
                let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: entry.date)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                center.add(UNNotificationRequest(identifier: entry.id, content: content, trigger: trigger))
            }

            if !desiredIds.isEmpty {
                let merged = persistedIds.union(desiredIds)
                if merged.count != persistedIds.count {
                    defaults.set(Array(merged), forKey: persistedKey)
                }
            }
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let allowSound = isAudibleChoreLockAlert(notification.request.identifier) && isWithinAudibleWindow()
        completionHandler(allowSound ? [.banner, .sound, .badge, .list] : [.banner, .badge, .list])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let actionId = response.actionIdentifier
        let info = response.notification.request.content.userInfo

        // Store dwell notification: route straight to chorelock://store?name=... (opens list + Live Activity).
        if let storeName = info["storeName"] as? String, !storeName.isEmpty {
            DispatchQueue.main.async {
                if let url = ChoreLockSharedConfig.storeURL(storeName: storeName) {
                    UIApplication.shared.open(url)
                }
            }
            completionHandler()
            return
        }

        let kind = (info["kind"] as? String) ?? "chore"
        let itemId = (info["id"] as? Int) ?? 0
        let title = (info["title"] as? String) ?? response.notification.request.content.body

        if actionId == Self.actionVerifyNow
            || (actionId == UNNotificationDefaultActionIdentifier && (info["deepLink"] as? String)?.isEmpty == false) {
            let link = (info["deepLink"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                ?? "chorelock://verify/\(itemId)"
            DispatchQueue.main.async {
                if let url = URL(string: link) {
                    UIApplication.shared.open(url)
                }
            }
            completionHandler()
            return
        }

        guard itemId > 0 else {
            completionHandler()
            return
        }

        let preset: String?
        switch actionId {
        case Self.actionSnooze30m: preset = "30m"
        case Self.actionSnooze1h: preset = "1h"
        case Self.actionSnooze3h: preset = "3h"
        case Self.actionSnooze8am: preset = "until_8am"
        default: preset = nil
        }

        if let preset {
            scheduleSnoozeFollowUp(kind: kind, id: itemId, title: title, preset: preset)
            sendBackgroundAction(path: "/api/tardy/snooze", body: ["kind": kind, "id": itemId, "preset": preset], completion: completionHandler)
            return
        }

        if actionId == Self.actionMarkDone {
            let path = kind == "todo" ? "/api/todos/\(itemId)/toggle" : "/api/chores/\(itemId)/complete"
            sendBackgroundAction(path: path, body: [:], completion: completionHandler)
            return
        }

        completionHandler()
    }

    private func sendBackgroundAction(path: String, body: [String: Any], completion: @escaping () -> Void) {
        guard let url = URL(string: "\(serverBaseURL)\(path)") else {
            completion()
            return
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 10
        req.setValue(ownerToken, forHTTPHeaderField: "X-Owner-Token")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        URLSession.shared.dataTask(with: req) { _, _, _ in
            DispatchQueue.main.async { completion() }
        }.resume()
    }

    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// Date-specific cancellable journal reminder starting at 7 PM local time.
    /// Automatically cancels once 4 nights are complete this week or today's entry qualifies (30+ words).
    func syncEveningJournalNotification(
        promptTime: String,
        todayISO: String = "",
        nightsThisWeek: Int = 0,
        doneToday: Bool = false,
        requiredTonight: Bool = false,
        homeTriggered: Bool = false
    ) {
        let center = UNUserNotificationCenter.current()
        let ids = ["evening-journal", "evening-journal-19", "evening-journal-2045"]
        center.removePendingNotificationRequests(withIdentifiers: ids)

        // Never notify until home trigger has fired, once 4 nights are earned, or once today is done
        if !homeTriggered || nightsThisWeek >= 4 || doneToday {
            center.removeDeliveredNotifications(withIdentifiers: ids)
            return
        }

        let parts = promptTime.split(separator: ":").compactMap { Int($0) }
        let startHour = parts.count == 2 ? parts[0] : 19
        let startMinute = parts.count == 2 ? parts[1] : 0

        let cal = Calendar.current
        let now = Date()
        var comps = cal.dateComponents([.year, .month, .day], from: now)
        comps.hour = startHour
        comps.minute = startMinute
        comps.second = 0

        if let fire1 = cal.date(from: comps), fire1 > now {
            let content = UNMutableNotificationContent()
            content.title = "Evening Journal"
            content.body = requiredTonight
                ? "Due by 9 PM tonight (\(nightsThisWeek)/4 nights this week)."
                : "30+ words tonight counts toward your 4 weekly nights (\(nightsThisWeek)/4)."
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            center.add(UNNotificationRequest(identifier: "evening-journal-19", content: content, trigger: trigger))
        }

        // Audible mandatory 8:45 PM warning tonight (never clamped to 8 AM next morning).
        if requiredTonight {
            var comps2 = cal.dateComponents([.year, .month, .day], from: now)
            comps2.hour = 20
            comps2.minute = 45
            comps2.second = 0
            if let fire2 = cal.date(from: comps2), fire2 > now {
                let c2 = UNMutableNotificationContent()
                c2.title = "Evening Journal · 9 PM"
                c2.body = "15 minutes left to log tonight's journal."
                c2.sound = .default
                c2.interruptionLevel = .timeSensitive
                let t2 = UNCalendarNotificationTrigger(dateMatching: comps2, repeats: false)
                center.add(UNNotificationRequest(identifier: "evening-journal-2045", content: c2, trigger: t2))
            }
        }
    }

    func sendCalmReminder(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let req = UNNotificationRequest(identifier: "calm-\(UUID().uuidString)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }

    func sendUrgentAlert(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let req = UNNotificationRequest(identifier: "urgent-\(UUID().uuidString)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }

    func sendInvasiveFailureAlert(choreId: Int, choreTitle: String, reason: String) {
        // Calm single notification only — no 45-second repeating invasive alarm
        let center = UNUserNotificationCenter.current()
        cancelFailureAlerts(for: choreId)
        let content = UNMutableNotificationContent()
        content.title = choreTitle
        content.body = reason.isEmpty ? "Photo check needs another look." : reason
        center.add(UNNotificationRequest(identifier: "fail-\(choreId)-0", content: content, trigger: nil))
    }

    func cancelFailureAlerts(for choreId: Int) {
        let ids = ["fail-\(choreId)-0", "fail-\(choreId)-1"]
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    func scheduleArrivalKitchenPesters() {
        let center = UNUserNotificationCenter.current()
        cancelArrivalKitchenPesters()

        // Single calm arrival reminder only (no repeating critical pester storm)
        let content = UNMutableNotificationContent()
        content.title = "Welcome Home — Kitchen Check"
        content.body = "Quick sink & dishwasher check when you're ready."
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        center.add(UNNotificationRequest(identifier: "arrival-kitchen-0", content: content, trigger: trigger))
    }

    func cancelArrivalKitchenPesters() {
        let ids = (0..<4).map { "arrival-kitchen-\($0)" }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    func scheduleSweepDoneTimer(seconds: TimeInterval) {
        let center = UNUserNotificationCenter.current()
        let id = "sweep-timer-done"
        center.removePendingNotificationRequests(withIdentifiers: [id])
        let content = UNMutableNotificationContent()
        content.title = "Sweep Complete"
        content.body = "Timer finished — great work."
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(5, seconds), repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    func scheduleChoreReminder(choreId: Int, choreTitle: String, fireDate: Date) {
        let interval = max(5, fireDate.timeIntervalSinceNow)
        let content = UNMutableNotificationContent()
        content.title = "Chore Reminder"
        content.body = choreTitle
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let id = "chore-rem-\(choreId)-\(Int(fireDate.timeIntervalSince1970))"
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    private func stableNotificationKey(_ text: String) -> Int {
        var hash: UInt64 = 5381
        for byte in text.utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        return Int(hash % 100000)
    }

    /// Due-date/time-based reminders (no fake creation-offset timers).
    func scheduleLifePriorityReminders(title: String, priority: String, dueDate: String = "", dueTime: String = "") {
        let center = UNUserNotificationCenter.current()
        let key = stableNotificationKey(title)
        let ids = (0..<4).map { "life-\(key)-\($0)" }
        center.removePendingNotificationRequests(withIdentifiers: ids)

        let trimmedDate = dueDate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedDate.count >= 10 else { return }
        let dayFmt = DateFormatter()
        dayFmt.calendar = Calendar.current
        dayFmt.timeZone = TimeZone.current
        dayFmt.locale = Locale(identifier: "en_US_POSIX")
        dayFmt.dateFormat = "yyyy-MM-dd"
        guard let day = dayFmt.date(from: String(trimmedDate.prefix(10))) else { return }

        var hour = 20
        var minute = 0
        let trimmedTime = dueTime.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTime.isEmpty {
            let parts = trimmedTime.split(separator: ":")
            if parts.count >= 2, let h = Int(parts[0]), let m = Int(parts[1]) {
                hour = min(23, max(0, h))
                minute = min(59, max(0, m))
            }
        }
        guard let dueDateTime = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: day) else { return }

        let normPriority: String
        switch priority.lowercased() {
        case "urgent", "critical": normPriority = "urgent"
        case "important", "high": normPriority = "important"
        default: normPriority = "normal"
        }

        let offsets: [(TimeInterval, String)]
        switch normPriority {
        case "urgent":
            offsets = [(-12.0 * 3600.0, "Urgent — 12h left"), (-2.0 * 3600.0, "Urgent — 2h left")]
        case "important":
            offsets = [(-24.0 * 3600.0, "Important — due tomorrow"), (-2.0 * 3600.0, "Important — due soon")]
        default:
            offsets = [(-24.0 * 3600.0, "Due tomorrow"), (-6.0 * 3600.0, "Due in 6h")]
        }

        let now = Date()
        var scheduled = 0
        for (fireDate, label) in offsets {
            let target = dueDateTime.addingTimeInterval(fireDate)
            guard target > now.addingTimeInterval(60) else { continue }
            let content = UNMutableNotificationContent()
            content.title = label
            content.body = title
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            let interval = target.timeIntervalSince(now)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            center.add(UNNotificationRequest(identifier: "life-\(key)-\(scheduled)", content: content, trigger: trigger))
            scheduled += 1
        }
    }

    func scheduleConfirmation2Ready(choreId: Int, choreTitle: String, delaySeconds: Int) {
        let center = UNUserNotificationCenter.current()
        let id = "confirm2-\(choreId)"
        center.removePendingNotificationRequests(withIdentifiers: [id])
        let content = UNMutableNotificationContent()
        content.title = "Ready for your after photo"
        content.body = "Take your after photo for \(choreTitle)."
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(max(10, delaySeconds)), repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    /// Schedule external iOS notifications 1 month (30d), 1 week (7d), 2 days before, and morning-of for a maintenance chore.
    func scheduleMaintenanceAlerts(choreId: Int, choreTitle: String, dueDate: Date) {
        let center = UNUserNotificationCenter.current()
        let offsets: [(days: Int, label: String)] = [
            (30, "in 1 month"),
            (7, "in 1 week"),
            (2, "in 2 days"),
            (0, "today"),
        ]
        let prefix = "maint-\(choreId)-"
        center.removePendingNotificationRequests(withIdentifiers: offsets.map { "\(prefix)\($0.days)" })

        let cal = Calendar.current
        for item in offsets {
            guard let targetDay = cal.date(byAdding: .day, value: -item.days, to: dueDate) else { continue }
            var comps = cal.dateComponents([.year, .month, .day], from: targetDay)
            comps.hour = 9
            comps.minute = 0
            comps.second = 0
            guard let fireDate = cal.date(from: comps), fireDate > Date() else { continue }
            let content = UNMutableNotificationContent()
            content.title = "Maintenance Reminder"
            content.body = "\(choreTitle) is scheduled \(item.label)."
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            center.add(UNNotificationRequest(identifier: "\(prefix)\(item.days)", content: content, trigger: trigger))
        }
    }

    // MARK: - Ask ChoreLock Assistant Reminders (Rolling 7-Day Budget)

    func syncAssistantReminders(_ reminders: [ServerReminder]) {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            let existingAssistantIds = pending
                .map(\.identifier)
                .filter { $0.hasPrefix("assistant.time.") }
            let nonAssistantCount = pending.count - existingAssistantIds.count
            // Respect Apple's 64-notification ceiling while reserving 8 slots for urgent/geofence events
            let budget = max(0, min(48, 64 - nonAssistantCount - 8))

            let isoFmt = DateFormatter()
            isoFmt.calendar = Calendar.current
            isoFmt.timeZone = TimeZone.current
            isoFmt.locale = Locale(identifier: "en_US_POSIX")
            isoFmt.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"

            var candidates: [(id: String, date: Date, reminder: ServerReminder)] = []
            let now = Date()
            let activeIds = Set(reminders.filter { $0.state == "active" && $0.triggerKind == "time" }.map(\.id))
            for rem in reminders where rem.state == "active" && rem.triggerKind == "time" {
                for occ in rem.upcomingOccurrences ?? [] {
                    let clean = String(occ.prefix(19))
                    guard let fireDate = isoFmt.date(from: clean), fireDate > now.addingTimeInterval(2) else { continue }
                    let safeKey = clean.replacingOccurrences(of: ":", with: "").replacingOccurrences(of: "-", with: "")
                    candidates.append((id: "assistant.time.\(rem.id).\(safeKey)", date: fireDate, reminder: rem))
                }
            }
            candidates.sort { $0.date < $1.date }
            let desired = Array(candidates.prefix(budget))
            let desiredIds = Set(desired.map(\.id))

            // Remove stale assistant notifications, but NEVER cancel an imminent (<60s)
            // notification whose parent reminder is still active!
            let pendingById = Dictionary(uniqueKeysWithValues: pending.map { ($0.identifier, $0) })
            let toRemove = existingAssistantIds.filter { ident in
                if desiredIds.contains(ident) { return false }
                let parts = ident.split(separator: ".")
                if parts.count >= 3, let rid = Int(parts[2]), activeIds.contains(rid),
                   let req = pendingById[ident],
                   let calTrig = req.trigger as? UNCalendarNotificationTrigger,
                   let nextFire = calTrig.nextTriggerDate(),
                   nextFire > now.addingTimeInterval(-5) && nextFire < now.addingTimeInterval(60) {
                    return false
                }
                return true
            }
            if !toRemove.isEmpty {
                center.removePendingNotificationRequests(withIdentifiers: toRemove)
            }

            let existingSet = Set(existingAssistantIds)
            for item in desired where !existingSet.contains(item.id) {
                let content = UNMutableNotificationContent()
                content.title = "ChoreLock Reminder"
                content.body = item.reminder.message
                content.threadIdentifier = "assistant-\(item.reminder.id)"
                if let tid = item.reminder.targetId, tid > 0, let tk = item.reminder.targetKind, !tk.isEmpty {
                    content.categoryIdentifier = Self.tardyCategoryId
                    content.userInfo = [
                        "kind": tk,
                        "id": tid,
                        "title": item.reminder.message,
                    ]
                }
                let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: item.date)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger))
            }
        }
    }
}
