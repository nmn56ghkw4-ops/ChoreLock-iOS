import ActivityKit
import Foundation

/// Shared constants & Live Activity attributes compiled into both ChoreLock and ChoreLockWidget.
/// No App Groups entitlement is used (free Apple ID sideloading friendly).
enum ChoreLockSharedConfig {
    static let defaultServerURL = "https://LocalValue01X"
    static let ownerToken = (Bundle.main.object(forInfoDictionaryKey: "LocalOwnerToken") as? String) ?? ""

    static var serverBaseURL: String {
        let saved = UserDefaults.standard.string(forKey: "chorelock_server_url")
        let raw: String
        if let saved, !saved.isEmpty,
           !saved.contains("LocalValue03X"),
           !saved.contains("LocalValue02X"),
           !saved.contains("LocalValue00X") {
            raw = saved
        } else {
            raw = defaultServerURL
        }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    static func deepLink(_ host: String, queryItems: [URLQueryItem] = []) -> URL? {
        var components = URLComponents()
        components.scheme = "chorelock"
        components.host = host
        if !queryItems.isEmpty { components.queryItems = queryItems }
        return components.url
    }

    static func verifyURL(choreId: Int) -> URL? {
        URL(string: "chorelock://verify/\(choreId)")
    }

    static func storeURL(storeName: String) -> URL? {
        var components = URLComponents()
        components.scheme = "chorelock"
        components.host = "store"
        components.queryItems = [URLQueryItem(name: "name", value: storeName)]
        return components.url
    }

    static func tabURL(_ tab: String) -> URL? {
        URL(string: "chorelock://tab/\(tab)")
    }

    static func shoppingListURL(listId: Int, category: String? = nil) -> URL? {
        var components = URLComponents()
        components.scheme = "chorelock"
        components.host = "list"
        components.path = "/\(listId)"
        if let category, !category.isEmpty {
            components.queryItems = [URLQueryItem(name: "category", value: category)]
        }
        return components.url
    }

    static var journalURL: URL { URL(string: "chorelock://journal")! }
    static var kitchenURL: URL { URL(string: "chorelock://kitchen")! }
    static var sweepURL: URL { URL(string: "chorelock://sweep")! }
    static var frictionURL: URL { URL(string: "chorelock://friction")! }

    /// Parses server ISO-8601 local timestamps ("2026-12-28T14:30:00" or fractional/TZ variants).
    static func parseServerDate(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = iso.date(from: s) { return d }
        iso.formatOptions = [.withInternetDateTime]
        if let d = iso.date(from: s) { return d }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = .current
        for fmt in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm"] {
            df.dateFormat = fmt
            if let d = df.date(from: String(s.prefix(19))) { return d }
        }
        return nil
    }

    /// Generates 3 distinct plausible multiple-choice answers for Lock Screen math friction.
    static func mathChoices(for answer: Int) -> [Int] {
        let offsets = [-3, -2, -1, 1, 2, 3, 4, -4, 5, 10]
        let pick1 = answer + offsets[abs(answer) % 4]
        let pick2 = answer + offsets[4 + (abs(answer * 3) % 5)]
        var set = Set([answer, max(1, pick1), max(2, pick2)])
        var nudge = 1
        while set.count < 3 {
            set.insert(answer + nudge)
            nudge += 1
        }
        return Array(set).sorted()
    }
}

struct LiveChoreRow: Codable, Hashable, Sendable, Identifiable {
    var id: Int
    var title: String
    var priority: String
    var requirePhoto: Bool
    var dueTime: String
    var durationMinutes: Int
    var proofStage: String
    var minutesLate: Int

    init(
        id: Int,
        title: String,
        priority: String = "normal",
        requirePhoto: Bool = false,
        dueTime: String = "",
        durationMinutes: Int = 0,
        proofStage: String = "",
        minutesLate: Int = 0
    ) {
        self.id = id
        self.title = title
        self.priority = priority
        self.requirePhoto = requirePhoto
        self.dueTime = dueTime
        self.durationMinutes = durationMinutes
        self.proofStage = proofStage
        self.minutesLate = minutesLate
    }
}

struct DailyChoresAttributes: ActivityAttributes, Sendable {
    struct ContentState: Codable, Hashable, Sendable {
        var score100: Int
        var isOffDay: Bool
        var headline: String
        var items: [LiveChoreRow]
        var updatedAt: Date

        // Event-driven ticking countdowns (rendered locally at 60fps by ActivityKit)
        var lockAt: Date?
        var sweepEndsAt: Date?
        var cooldownEndsAt: Date?
        var overrideEndsAt: Date?
        var beforeAfterReadyAt: Date?
        var beforeAfterChoreId: Int?
        var beforeAfterChoreTitle: String?

        // Shortest-path & proof awareness
        var tier: String
        var requirementsRemaining: [String]
        var kitchenPrompt: String
        var journalRequiredTonight: Bool

        // Lock Screen 3-chip math friction gate
        var mathQuestion: String?
        var mathAnswer: Int?
        var mathChoices: [Int]
        var frictionPassesToday: Int
        var frictionMaxPasses: Int

        init(
            score100: Int = 0,
            isOffDay: Bool = false,
            headline: String = "",
            items: [LiveChoreRow] = [],
            updatedAt: Date = Date(),
            lockAt: Date? = nil,
            sweepEndsAt: Date? = nil,
            cooldownEndsAt: Date? = nil,
            overrideEndsAt: Date? = nil,
            beforeAfterReadyAt: Date? = nil,
            beforeAfterChoreId: Int? = nil,
            beforeAfterChoreTitle: String? = nil,
            tier: String = "OK",
            requirementsRemaining: [String] = [],
            kitchenPrompt: String = "",
            journalRequiredTonight: Bool = false,
            mathQuestion: String? = nil,
            mathAnswer: Int? = nil,
            mathChoices: [Int] = [],
            frictionPassesToday: Int = 0,
            frictionMaxPasses: Int = 2
        ) {
            self.score100 = score100
            self.isOffDay = isOffDay
            self.headline = headline
            self.items = items
            self.updatedAt = updatedAt
            self.lockAt = lockAt
            self.sweepEndsAt = sweepEndsAt
            self.cooldownEndsAt = cooldownEndsAt
            self.overrideEndsAt = overrideEndsAt
            self.beforeAfterReadyAt = beforeAfterReadyAt
            self.beforeAfterChoreId = beforeAfterChoreId
            self.beforeAfterChoreTitle = beforeAfterChoreTitle
            self.tier = tier
            self.requirementsRemaining = requirementsRemaining
            self.kitchenPrompt = kitchenPrompt
            self.journalRequiredTonight = journalRequiredTonight
            self.mathQuestion = mathQuestion
            self.mathAnswer = mathAnswer
            self.mathChoices = mathChoices
            self.frictionPassesToday = frictionPassesToday
            self.frictionMaxPasses = frictionMaxPasses
        }

        /// Active highest-priority countdown deadline for Dynamic Island & Lock Screen ticking timer.
        var activeTimer: (label: String, target: Date)? {
            let now = Date()
            if let s = sweepEndsAt, s > now { return ("Sweep", s) }
            if let b = beforeAfterReadyAt, b > now { return ("After photo", b) }
            if let c = cooldownEndsAt, c > now { return ("Cooldown", c) }
            if let l = lockAt, l > now, !requirementsRemaining.isEmpty { return ("Grace", l) }
            if let o = overrideEndsAt, o > now { return ("Override", o) }
            return nil
        }

        /// Signature ignoring `updatedAt` so polling never spams redundant ActivityKit updates.
        var changeSignature: String {
            let itemSig = items.map { "\($0.id):\($0.title):\($0.priority):\($0.proofStage)" }.joined(separator: "|")
            let timers = [lockAt, sweepEndsAt, cooldownEndsAt, overrideEndsAt, beforeAfterReadyAt]
                .map { $0.map { String(Int($0.timeIntervalSince1970)) } ?? "-" }
                .joined(separator: ",")
            return "\(score100)|\(isOffDay)|\(tier)|\(headline)|\(requirementsRemaining.joined(separator: ","))|\(kitchenPrompt)|\(journalRequiredTonight)|\(timers)|\(mathQuestion ?? "")|\(frictionPassesToday)|\(itemSig)"
        }
    }

    var startedAt: Date

    init(startedAt: Date = Date()) {
        self.startedAt = startedAt
    }
}

struct LiveShopRow: Codable, Hashable, Sendable, Identifiable {
    var id: Int
    var name: String
    var checked: Bool
    var aisle: String
    var quantity: String
    var assignedTo: String

    init(
        id: Int,
        name: String,
        checked: Bool = false,
        aisle: String = "",
        quantity: String = "",
        assignedTo: String = ""
    ) {
        self.id = id
        self.name = name
        self.checked = checked
        self.aisle = aisle
        self.quantity = quantity
        self.assignedTo = assignedTo
    }
}

struct LiveErrandRow: Codable, Hashable, Sendable, Identifiable {
    var id: Int
    var title: String
    var done: Bool

    init(id: Int, title: String, done: Bool = false) {
        self.id = id
        self.title = title
        self.done = done
    }
}

struct StoreShoppingAttributes: ActivityAttributes, Sendable {
    struct ContentState: Codable, Hashable, Sendable {
        var storeName: String
        var totalOpen: Int
        var items: [LiveShopRow]
        var errands: [LiveErrandRow]
        var lastCheckedItemId: Int?
        var lastCheckedItemName: String?
        var updatedAt: Date

        init(
            storeName: String = "",
            totalOpen: Int = 0,
            items: [LiveShopRow] = [],
            errands: [LiveErrandRow] = [],
            lastCheckedItemId: Int? = nil,
            lastCheckedItemName: String? = nil,
            updatedAt: Date = Date()
        ) {
            self.storeName = storeName
            self.totalOpen = totalOpen
            self.items = items
            self.errands = errands
            self.lastCheckedItemId = lastCheckedItemId
            self.lastCheckedItemName = lastCheckedItemName
            self.updatedAt = updatedAt
        }

        var openErrandsCount: Int { errands.filter { !$0.done }.count }

        var changeSignature: String {
            let itemSig = items.map { "\($0.id):\($0.checked):\($0.aisle)" }.joined(separator: "|")
            let errSig = errands.map { "\($0.id):\($0.done)" }.joined(separator: "|")
            return "\(storeName)|\(totalOpen)|\(lastCheckedItemId ?? 0)|\(itemSig)|\(errSig)"
        }
    }

    var startedAt: Date

    init(startedAt: Date = Date()) {
        self.startedAt = startedAt
    }
}
