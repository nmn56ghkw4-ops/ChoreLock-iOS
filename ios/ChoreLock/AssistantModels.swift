import Foundation

// MARK: - Ask ChoreLock Assistant & Server Reminder Models

struct AssistantContext: Identifiable, Equatable {
    let id = UUID()
    let kind: String          // "shopping_item", "chore", "life", "calendar_event", "global"
    let itemId: Int?
    let label: String
    var startIso: String? = nil
    var location: String? = nil
    var notes: String? = nil

    func toPayload() -> [String: Any]? {
        if kind == "global" { return nil }
        var out: [String: Any] = ["kind": kind]
        if let itemId, itemId > 0 { out["id"] = itemId }
        if !label.isEmpty { out["title"] = label }
        if let startIso, !startIso.isEmpty { out["start_iso"] = startIso }
        if let location, !location.isEmpty { out["location"] = location }
        if let notes, !notes.isEmpty { out["notes"] = notes }
        return out
    }
}

struct AssistantStep: Codable, Identifiable {
    let id: String
    let type: String
    var enabled: Bool
    var dependsOn: [String]? = nil
    var summary: String
    var subtitle: String? = nil
    var warnings: [String]? = nil
    var disabledReason: String? = nil
    var args: AssistantStepArgs? = nil

    enum CodingKeys: String, CodingKey {
        case id, type, enabled, summary, subtitle, warnings, args
        case dependsOn = "depends_on"
        case disabledReason = "disabled_reason"
    }
}

struct AssistantStepArgs: Codable {
    var name: String? = nil
    var title: String? = nil
    var message: String? = nil
    var quantity: String? = nil
    var note: String? = nil
    var notes: String? = nil
    var aisle: String? = nil
    var priority: String? = nil
    var dueDate: String? = nil
    var dueTime: String? = nil
    var preset: String? = nil
    var kind: String? = nil
    var startIso: String? = nil
    var location: String? = nil
    var sharedWithLocalValue08X: Bool? = nil
    var schedule: AssistantChoreSchedule? = nil
    var trigger: AssistantReminderTrigger? = nil
    var stop: AssistantReminderStop? = nil

    enum CodingKeys: String, CodingKey {
        case name, title, message, quantity, note, notes, aisle, priority, preset, kind, location, schedule, trigger, stop
        case dueDate = "due_date"
        case dueTime = "due_time"
        case startIso = "start_iso"
        case sharedWithLocalValue08X = "shared_with_LocalValue09X"
    }
}

struct AssistantChoreSchedule: Codable {
    var mode: String? = nil
    var day: String? = nil
    var dueTime: String? = nil
    var intervalDays: Int? = nil
    var scheduledDate: String? = nil

    enum CodingKeys: String, CodingKey {
        case mode, day
        case dueTime = "due_time"
        case intervalDays = "interval_days"
        case scheduledDate = "scheduled_date"
    }
}

struct AssistantReminderTrigger: Codable {
    var kind: String? = nil
    var at: String? = nil
    var event: String? = nil
    var delayMinutes: Int? = nil
    var locationName: String? = nil

    enum CodingKeys: String, CodingKey {
        case kind, at, event
        case delayMinutes = "delay_minutes"
        case locationName = "location_name"
    }
}

struct AssistantReminderStop: Codable {
    var onCompletion: Bool? = nil
    var maxOccurrences: Int? = nil

    enum CodingKeys: String, CodingKey {
        case onCompletion = "on_completion"
        case maxOccurrences = "max_occurrences"
    }
}

struct AssistantUnresolved: Codable, Identifiable {
    var id: String { "\(stepId)-\(field)" }
    let stepId: String
    let field: String
    let reason: String

    enum CodingKeys: String, CodingKey {
        case field, reason
        case stepId = "step_id"
    }
}

struct AssistantPlanResponse: Codable {
    let schemaVersion: Int?
    let planId: String
    let revision: Int
    let signature: String
    let expiresAt: String
    let title: String
    let assistantNote: String?
    let steps: [AssistantStep]
    let warnings: [String]?
    let unresolved: [AssistantUnresolved]?
    let canExecute: Bool

    enum CodingKeys: String, CodingKey {
        case revision, signature, title, steps, warnings, unresolved
        case schemaVersion = "schema_version"
        case planId = "plan_id"
        case expiresAt = "expires_at"
        case assistantNote = "assistant_note"
        case canExecute = "can_execute"
    }
}

struct AssistantStepOutcome: Codable, Identifiable {
    var id: String { stepId }
    let stepId: String
    let type: String
    let effect: String
    let summary: String?

    enum CodingKeys: String, CodingKey {
        case type, effect, summary
        case stepId = "step_id"
    }
}

struct AssistantExecuteResponse: Codable {
    let executionId: String
    let planId: String
    let state: String
    let results: [AssistantStepOutcome]?
    let reminderSync: String?
    let undoAvailable: Bool?
    let status: StatusResponse?

    enum CodingKeys: String, CodingKey {
        case state, results, status
        case executionId = "execution_id"
        case planId = "plan_id"
        case reminderSync = "reminder_sync"
        case undoAvailable = "undo_available"
    }
}

struct ServerReminder: Codable, Identifiable {
    let id: Int
    let targetKind: String?
    let targetId: Int?
    let message: String
    let triggerKind: String
    let revision: Int
    let state: String
    let syncState: String?
    let stopOnCompletion: Bool?
    let preset: String?
    let upcomingOccurrences: [String]?
    let nextFireAt: String?

    enum CodingKeys: String, CodingKey {
        case id, message, revision, state, preset
        case targetKind = "target_kind"
        case targetId = "target_id"
        case triggerKind = "trigger_kind"
        case syncState = "sync_state"
        case stopOnCompletion = "stop_on_completion"
        case upcomingOccurrences = "upcoming_occurrences"
        case nextFireAt = "next_fire_at"
    }
}

struct ServerLocationReminder: Codable, Identifiable {
    let id: Int
    let targetKind: String?
    let targetId: Int?
    let message: String
    let revision: Int
    let state: String
    let locationId: Int
    let locationName: String
    let event: String          // "entry" | "exit"
    let delayMinutes: Int
    let latitude: Double
    let longitude: Double
    let radiusMeters: Double

    enum CodingKeys: String, CodingKey {
        case id, message, revision, state, event, latitude, longitude
        case targetKind = "target_kind"
        case targetId = "target_id"
        case locationId = "location_id"
        case locationName = "location_name"
        case delayMinutes = "delay_minutes"
        case radiusMeters = "radius_meters"
    }
}
