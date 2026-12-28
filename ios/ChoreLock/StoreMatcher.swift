import Foundation

struct StoreMatchResult {
    let normalizedStore: String
    let primaryListId: Int?
    let matchedLists: [ShoppingList]
    let openItems: [ShoppingItem]
    let openTodos: [TodoItem]

    var totalCount: Int { openItems.count + openTodos.count }

    var summaryBody: String? {
        let names = openItems.map(\.name) + openTodos.map(\.title)
        guard !names.isEmpty else { return nil }
        let preview = names.prefix(3).joined(separator: ", ")
        let extra = names.count > 3 ? " +\(names.count - 3) more" : ""
        return "\(names.count) item\(names.count == 1 ? "" : "s"): \(preview)\(extra)"
    }
}

enum StoreMatcher {
    static func normalize(_ raw: String) -> String {
        let base = raw.components(separatedBy: "(").first ?? raw
        return base.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    static func namesMatch(_ a: String, _ b: String) -> Bool {
        let na = normalize(a)
        let nb = normalize(b)
        guard !na.isEmpty, !nb.isEmpty else { return false }
        return na == nb || na.contains(nb) || nb.contains(na)
    }

    static func match(storeName: String, in status: StatusResponse) -> StoreMatchResult {
        let norm = normalize(storeName)
        guard !norm.isEmpty else {
            return StoreMatchResult(normalizedStore: "", primaryListId: nil, matchedLists: [], openItems: [], openTodos: [])
        }

        // 1. Direct matching shopping lists by name or canonicalStore
        let directLists = status.shoppingLists.filter { lst in
            namesMatch(lst.name, storeName) || namesMatch(lst.canonicalStore ?? "", storeName)
        }
        var matchedListIds = Set(directLists.map(\.id))
        var matchedLists = directLists

        // 2. Include combined same-category lists if any matched list belongs to a combined group
        let combinedCategories = Set(directLists.compactMap { lst -> String? in
            guard let cat = lst.storeCategory, !cat.isEmpty else { return nil }
            return cat
        })
        if !combinedCategories.isEmpty {
            for lst in status.shoppingLists where !matchedListIds.contains(lst.id) {
                if let cat = lst.storeCategory, combinedCategories.contains(cat), !(lst.combinedGroup ?? "").isEmpty {
                    matchedListIds.insert(lst.id)
                    matchedLists.append(lst)
                }
            }
        }

        // 3. Unique unchecked shopping items from matched lists + items with matching storeHint
        var seenItemIds = Set<Int>()
        var openItems: [ShoppingItem] = []
        for lst in matchedLists {
            for item in lst.items where !item.checked && !seenItemIds.contains(item.id) {
                seenItemIds.insert(item.id)
                openItems.append(item)
            }
        }
        for lst in status.shoppingLists {
            for item in lst.items where !item.checked && !seenItemIds.contains(item.id) {
                if namesMatch(item.storeHint ?? "", storeName) {
                    seenItemIds.insert(item.id)
                    openItems.append(item)
                }
            }
        }

        // 4. Matching open Life todos (by storeTag or title containing normalized store)
        let openTodos = (status.todos ?? []).filter { todo in
            guard !todo.done else { return false }
            if namesMatch(todo.storeTag ?? "", storeName) { return true }
            return namesMatch(todo.title, storeName)
        }

        return StoreMatchResult(
            normalizedStore: norm,
            primaryListId: directLists.first?.id ?? matchedLists.first?.id,
            matchedLists: matchedLists,
            openItems: openItems,
            openTodos: openTodos
        )
    }
}
