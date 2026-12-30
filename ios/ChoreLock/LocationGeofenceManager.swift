import CoreLocation
import Foundation
import Network
import UIKit
import UserNotifications

/// Monitors Home and Store geofences reliably even when iOS wakes the app in the background.
/// - Home exit: immediately records departure (`POST /api/presence/leave`) inside a background task.
/// - Home entry: reports the return and renews home presence only while Wi-Fi and location agree.
/// - Store entry/exit: schedules a 4-minute UNTimeIntervalNotificationTrigger on entry and cancels it on exit
///   so drive-bys stay silent while parked visits reliably alert even while the app is suspended.
@MainActor
final class LocationGeofenceManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = LocationGeofenceManager()

    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published var activeStoreFilter: String? = nil
    @Published var activeStoreName: String? = nil
    @Published var monitoredCount: Int = 0
    @Published var isCapturingHome: Bool = false

    private let manager = CLLocationManager()
    private let wifiMonitor = NWPathMonitor(requiredInterfaceType: .wifi)
    private var homeState: CLRegionState = .unknown
    private var homeStateCheckedAt = Date.distantPast
    private var lastHomeStateRequest = Date.distantPast
    private var lastWiFiReport = Date.distantPast
    private var wifiConnected = false
    private var locationCompletion: ((Result<CLLocationCoordinate2D, Error>) -> Void)?
    private var activeLocationReminders: [ServerLocationReminder] = []
    private let locRemindersKey = "chorelock_location_reminders_v1"
    private var pendingAlwaysUpgrade = false

    var onArrivedHome: ((Bool) -> Void)?
    var onLeftHome: (() -> Void)?
    var onStoreArrival: ((String) -> String?)?

    /// Must stay inside the store parking lot for 4 minutes before dinging.
    private let storeDwellSeconds: TimeInterval = 240
    private let ownerToken = (Bundle.main.object(forInfoDictionaryKey: "LocalOwnerToken") as? String) ?? ""
    private let leftHomeDefaultsKey = "chorelock_last_left_home_at"
    private let returnedHomeDefaultsKey = "chorelock_returned_home_at"

    var hasCurrentHomeWiFi: Bool {
        homeState == .inside && wifiConnected && isAlwaysAuthorized
            && wifiMonitor.currentPath.status == .satisfied
            && manager.accuracyAuthorization == .fullAccuracy
            && Date().timeIntervalSince(homeStateCheckedAt) < 25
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

    var isAlwaysAuthorized: Bool {
        authorizationStatus == .authorizedAlways
    }

    var authorizationLabel: String {
        switch authorizationStatus {
        case .authorizedAlways:
            return "Always (Background Active)"
        case .authorizedWhenInUse:
            return "When In Use (Tap Enable to upgrade to Always)"
        case .denied, .restricted:
            return "Denied — enable Always in iOS Settings"
        case .notDetermined:
            return "Not Enabled"
        @unknown default:
            return "Unknown"
        }
    }

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        authorizationStatus = manager.authorizationStatus
        monitoredCount = manager.monitoredRegions.count
        wifiMonitor.pathUpdateHandler = { [weak self] path in
            let connected = path.status == .satisfied && path.usesInterfaceType(.wifi)
            Task { @MainActor in
                guard let self, self.wifiConnected != connected else { return }
                self.wifiConnected = connected
                self.lastWiFiReport = .distantPast
                if !connected {
                    NotificationManager.shared.stopAudibleAlert()
                    await self.reportHomeReturn()
                } else {
                    await self.refreshHomePresence()
                }
            }
        }
        wifiMonitor.start(queue: DispatchQueue(label: "ChoreLock.home-wifi"))
        if let raw = UserDefaults.standard.data(forKey: locRemindersKey),
           let decoded = try? JSONDecoder().decode([ServerLocationReminder].self, from: raw) {
            activeLocationReminders = decoded
        }
    }

    func requestPermission() {
        let current = manager.authorizationStatus
        authorizationStatus = current
        switch current {
        case .notDetermined:
            pendingAlwaysUpgrade = true
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse:
            manager.requestAlwaysAuthorization()
        case .denied, .restricted:
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        case .authorizedAlways:
            break
        @unknown default:
            manager.requestAlwaysAuthorization()
        }
    }

    func captureCurrentLocation(completion: @escaping (Result<CLLocationCoordinate2D, Error>) -> Void) {
        let st = manager.authorizationStatus
        if st == .denied || st == .restricted {
            completion(.failure(NSError(domain: "ChoreLockGeo", code: 1, userInfo: [NSLocalizedDescriptionKey: "Location permission denied. Enable it in iOS Settings."])))
            return
        }
        if st == .notDetermined {
            pendingAlwaysUpgrade = true
            manager.requestWhenInUseAuthorization()
        }
        isCapturingHome = true
        locationCompletion = completion
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.requestLocation()
    }

    func syncRegions(_ locations: [SavedLocation], locationReminders: [ServerLocationReminder] = []) {
        activeLocationReminders = locationReminders
        if let encoded = try? JSONEncoder().encode(locationReminders) {
            UserDefaults.standard.set(encoded, forKey: locRemindersKey)
        }
        guard CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else { return }

        let armedLocationIds = Set(locationReminders.filter { $0.state == "active" }.map(\.locationId))
        // Keep up to iOS's 20-region limit: Home first, active reminders next, then ordinary stores.
        let sorted = locations.sorted { lhs, rhs in
            if lhs.triggerType == "home" && rhs.triggerType != "home" { return true }
            if lhs.triggerType != "home" && rhs.triggerType == "home" { return false }
            let lhsArmed = armedLocationIds.contains(lhs.id)
            let rhsArmed = armedLocationIds.contains(rhs.id)
            if lhsArmed != rhsArmed { return lhsArmed }
            return lhs.id < rhs.id
        }
        let desired = Array(sorted.filter { $0.latitude != 0 || $0.longitude != 0 }.prefix(20))
        let desiredIds = Set(desired.map { "\($0.triggerType)|\($0.name)" })

        // Only remove stale regions and add/update changed ones (avoid thrashing active Home monitoring).
        let existingById = Dictionary(uniqueKeysWithValues: manager.monitoredRegions.map { ($0.identifier, $0) })
        for (id, region) in existingById where !desiredIds.contains(id) {
            manager.stopMonitoring(for: region)
        }
        for loc in desired {
            let center = CLLocationCoordinate2D(latitude: loc.latitude, longitude: loc.longitude)
            let minRadius: Double = (loc.triggerType == "home") ? 120 : 75
            let radius = min(max(loc.radiusMeters, minRadius), manager.maximumRegionMonitoringDistance)
            let id = "\(loc.triggerType)|\(loc.name)"
            if let existing = existingById[id] as? CLCircularRegion,
               abs(existing.center.latitude - center.latitude) < 0.0001,
               abs(existing.center.longitude - center.longitude) < 0.0001,
               abs(existing.radius - radius) < 5 {
                continue
            }
            if let existing = existingById[id] {
                manager.stopMonitoring(for: existing)
            }
            let region = CLCircularRegion(center: center, radius: radius, identifier: id)
            region.notifyOnEntry = true
            region.notifyOnExit = true
            manager.startMonitoring(for: region)
        }
        monitoredCount = manager.monitoredRegions.count
        if !desired.contains(where: { $0.triggerType == "home" }) {
            homeState = .unknown
            NotificationManager.shared.stopAudibleAlert()
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        let count = manager.monitoredRegions.count
        Task { @MainActor in
            self.authorizationStatus = status
            self.monitoredCount = count
            if status != .authorizedAlways || self.manager.accuracyAuthorization != .fullAccuracy {
                NotificationManager.shared.stopAudibleAlert()
                await self.reportHomeReturn()
            }
            if status == .authorizedWhenInUse && self.pendingAlwaysUpgrade {
                self.pendingAlwaysUpgrade = false
                self.manager.requestAlwaysAuthorization()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        Task { @MainActor in
            self.manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
            self.isCapturingHome = false
            if let cb = self.locationCompletion {
                self.locationCompletion = nil
                cb(.success(loc.coordinate))
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
            self.isCapturingHome = false
            if let cb = self.locationCompletion {
                self.locationCompletion = nil
                cb(.failure(error))
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didDetermineState state: CLRegionState, for region: CLRegion) {
        guard region.identifier.hasPrefix("home|") else { return }
        Task { @MainActor in
            switch state {
            case .inside:
                await self.handleHomeArrival()
            case .outside:
                await self.handleHomeDeparture()
            default:
                self.homeState = .unknown
                NotificationManager.shared.stopAudibleAlert()
                await self.reportHomeReturn()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        let regionId = region.identifier
        let parts = regionId.split(separator: "|", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return }
        let triggerType = parts[0]
        let name = parts[1]

        Task { @MainActor in
            if triggerType == "home" {
                await self.handleHomeArrival()
            } else {
                self.scheduleStoreArrivalNotification(regionId: regionId, triggerType: triggerType, name: name)
            }
            self.triggerAssistantLocationReminders(locationName: name, event: "entry")
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        let regionId = region.identifier
        let parts = regionId.split(separator: "|", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return }
        let triggerType = parts[0]
        let name = parts[1]

        Task { @MainActor in
            if triggerType == "home" {
                await self.handleHomeDeparture()
            } else {
                // Left the parking lot / drove past before 4-minute dwell finished -> cancel silently
                UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["geo-\(regionId)"])
            }
            self.triggerAssistantLocationReminders(locationName: name, event: "exit")
        }
    }

    private func triggerAssistantLocationReminders(locationName: String, event: String) {
        let targetLow = locationName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matching = activeLocationReminders.filter { rem in
            rem.state == "active"
                && rem.event.lowercased() == event
                && rem.locationName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == targetLow
        }
        guard !matching.isEmpty else { return }

        let center = UNUserNotificationCenter.current()
        for rem in matching {
            let delaySec = max(5.0, Double(rem.delayMinutes) * 60.0)
            let content = UNMutableNotificationContent()
            content.title = event == "exit" ? "Left \(rem.locationName)" : "Arrived at \(rem.locationName)"
            content.body = rem.message
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            content.threadIdentifier = "assistant-\(rem.id)"
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delaySec, repeats: false)
            let req = UNNotificationRequest(identifier: "assistant.geo.\(rem.id).\(event)", content: content, trigger: trigger)
            center.add(req)

            // Disarm locally once scheduled so crossing the boundary again doesn't double-fire
            activeLocationReminders.removeAll { $0.id == rem.id }
            if let encoded = try? JSONEncoder().encode(activeLocationReminders) {
                UserDefaults.standard.set(encoded, forKey: locRemindersKey)
            }
            Task { await self.ackAssistantLocationReminder(rem, event: event) }
        }
    }

    private func ackAssistantLocationReminder(_ rem: ServerLocationReminder, event: String) async {
        guard let url = URL(string: "\(serverBaseURL)/api/reminders/ack") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 10
        req.setValue(ownerToken, forHTTPHeaderField: "X-Owner-Token")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "device_id": "iphone",
            "receipts": [[
                "reminder_id": rem.id,
                "revision": rem.revision,
                "occurrence_key": "\(event)-\(Int(Date().timeIntervalSince1970))",
                "state": "scheduled",
            ]],
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        _ = try? await URLSession.shared.data(for: req)
    }

    // MARK: - Background-Safe Home Presence Reporting

    private static func presenceTimestamp(_ date: Date = Date()) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    func refreshHomePresence() async {
        let now = Date()
        if now.timeIntervalSince(lastHomeStateRequest) >= 15,
           let region = manager.monitoredRegions.first(where: { $0.identifier.hasPrefix("home|") }) {
            lastHomeStateRequest = now
            manager.requestState(for: region)
        }
        if hasCurrentHomeWiFi, now.timeIntervalSince(lastWiFiReport) >= 18 {
            await reportHomeReturn()
        }
    }

    private func handleHomeDeparture() async {
        let wasOutside = homeState == .outside
        homeState = .outside
        homeStateCheckedAt = Date()
        let defaults = UserDefaults.standard
        if defaults.string(forKey: returnedHomeDefaultsKey) == nil,
           let left = defaults.string(forKey: leftHomeDefaultsKey) {
            // Retry an offline departure on the first outside observation after a relaunch.
            if !wasOutside { _ = await sendPresence("leave", body: ["observed_at": left]) }
            return
        }

        let left = Self.presenceTimestamp()
        defaults.set(left, forKey: leftHomeDefaultsKey)
        defaults.removeObject(forKey: returnedHomeDefaultsKey)
        lastWiFiReport = .distantPast
        NotificationManager.shared.stopAudibleAlert()
        NotificationManager.shared.cancelHomePresenceAlerts()
        _ = await sendPresence("leave", body: ["observed_at": left])
        if homeState == .outside { onLeftHome?() }
    }

    private func handleHomeArrival() async {
        homeState = .inside
        homeStateCheckedAt = Date()
        let defaults = UserDefaults.standard
        if defaults.string(forKey: returnedHomeDefaultsKey) == nil {
            defaults.set(Self.presenceTimestamp(), forKey: returnedHomeDefaultsKey)
            await reportHomeReturn()
        } else if hasCurrentHomeWiFi, Date().timeIntervalSince(lastWiFiReport) >= 18 {
            await reportHomeReturn()
        }
    }

    private func reportHomeReturn() async {
        let defaults = UserDefaults.standard
        guard homeState != .outside, let returned = defaults.string(forKey: returnedHomeDefaultsKey) else { return }
        let hasWiFi = hasCurrentHomeWiFi
        lastWiFiReport = hasWiFi ? Date() : .distantPast
        var body: [String: Any] = [
            "observed_at": Self.presenceTimestamp(),
            "returned_home_at": returned,
            "wifi_connected": hasWiFi,
        ]
        if let left = defaults.string(forKey: leftHomeDefaultsKey) { body["left_home_at"] = left }
        guard let response = await sendPresence("home-wifi", body: body) else {
            lastWiFiReport = .distantPast
            return
        }
        guard hasCurrentHomeWiFi, defaults.string(forKey: returnedHomeDefaultsKey) == returned,
              response["newly_armed"] as? Bool == true else { return }
        NotificationManager.shared.sendWelcomeHomeNotification()
        onArrivedHome?(true)
    }

    private func sendPresence(_ event: String, body: [String: Any]) async -> [String: Any]? {
        guard let url = URL(string: "\(serverBaseURL)/api/presence/\(event)") else { return nil }
        var backgroundTask = UIBackgroundTaskIdentifier.invalid
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "ChoreLockHomePresence") {
            if backgroundTask != .invalid {
                UIApplication.shared.endBackgroundTask(backgroundTask)
                backgroundTask = .invalid
            }
        }
        defer {
            if backgroundTask != .invalid { UIApplication.shared.endBackgroundTask(backgroundTask) }
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 8
        req.setValue(ownerToken, forHTTPHeaderField: "X-Owner-Token")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var payload = body
        payload["include_status"] = false
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        guard let (data, response) = try? await URLSession.shared.data(for: req),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private func scheduleStoreArrivalNotification(regionId: String, triggerType: String, name: String) {
        let content = UNMutableNotificationContent()
        if triggerType == "grocery" {
            activeStoreFilter = "food"
            activeStoreName = name
            content.title = "At \(name)"
            content.body = onStoreArrival?(name) ?? "Tap to open your grocery list."
        } else {
            activeStoreFilter = "all"
            activeStoreName = name
            content.title = "At \(name)"
            content.body = onStoreArrival?(name) ?? "Tap to open your shopping list."
        }
        let fireDate = Date().addingTimeInterval(storeDwellSeconds)
        content.sound = NotificationManager.shared.notificationSound(for: fireDate)
        content.interruptionLevel = .timeSensitive
        content.userInfo = ["storeName": name]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: storeDwellSeconds, repeats: false)
        let req = UNNotificationRequest(identifier: "geo-\(regionId)", content: content, trigger: trigger)
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["geo-\(regionId)"])
        UNUserNotificationCenter.current().add(req)

    }
}
