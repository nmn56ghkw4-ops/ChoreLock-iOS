import Foundation

struct PendingOp: Codable {
    let method: String
    let path: String
    let bodyData: Data?
    var tempLocalId: Int? = nil

    static func shouldRetry(_ code: Int) -> Bool {
        [401, 403, 408, 425, 429].contains(code) || code >= 500
    }

    /// Resolve dependencies in the live queue, including edits appended during upload.
    func resolving(_ temporary: Int, to id: Int) -> PendingOp {
        let resolved = path.components(separatedBy: "/")
            .map { $0 == String(temporary) ? String(id) : $0 }.joined(separator: "/")
        var data = bodyData
        if let bodyData,
           var body = (try? JSONSerialization.jsonObject(with: bodyData)) as? [String: Any] {
            var changed = false
            for key in ["list_id", "target_list_id", "to_list_id", "todo_id", "chore_id"]
                where body[key] as? Int == temporary {
                body[key] = id
                changed = true
            }
            if changed { data = (try? JSONSerialization.data(withJSONObject: body)) ?? bodyData }
        }
        return PendingOp(method: method, path: resolved, bodyData: data, tempLocalId: tempLocalId)
    }

    static func nextID(after current: Int) -> Int {
        current == Int.min ? -1001 : current - 1
    }

    static func journalBody(mood: Int, content: String, date: String) -> [String: Any] {
        ["mood": mood, "content": content, "date": date]
    }
}
