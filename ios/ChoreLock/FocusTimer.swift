import Foundation

/// Persist transitions only. Display refreshes can arrive late or stop entirely.
struct FocusTimer: Codable {
    let occurrence: String
    let total: Int
    private(set) var deadline: Date?
    private var paused: TimeInterval

    init(minutes: Int, occurrence: String) {
        self.occurrence = occurrence
        total = (minutes > 0 ? min(minutes, 480) : 5) * 60
        paused = Double(total)
    }

    private func interval(at now: Date) -> TimeInterval {
        min(Double(total), max(0, deadline?.timeIntervalSince(now) ?? paused))
    }

    func seconds(at now: Date) -> Int { Int(ceil(interval(at: now))) }

    mutating func start(at now: Date) {
        guard deadline == nil else { return }
        if paused == 0 { reset() }
        deadline = now.addingTimeInterval(paused)
    }

    mutating func pause(at now: Date) {
        paused = interval(at: now)
        deadline = nil
    }

    mutating func reset() {
        deadline = nil
        paused = Double(total)
    }

    mutating func expire(at now: Date) -> Bool {
        guard let deadline, deadline <= now else { return false }
        pause(at: now)
        return true
    }

    func restored(from data: Data?, at now: Date) -> FocusTimer {
        guard let data, var saved = try? JSONDecoder().decode(Self.self, from: data),
              saved.occurrence == occurrence, (60...28800).contains(saved.total),
              (0...Double(saved.total)).contains(saved.paused),
              (saved.deadline?.timeIntervalSince(now) ?? 0) <= Double(saved.total)
        else { return self }
        _ = saved.expire(at: now)
        return saved
    }
}
