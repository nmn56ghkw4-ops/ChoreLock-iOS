import SwiftUI
import UIKit

// MARK: - Unified Premium Shopping Item Row (Shared between Dashboard Shopping & Shared Lists)

struct UnifiedShoppingItemRow: View {
    let item: ShoppingItem
    let activeLists: [ShoppingList]
    let showStoreBadge: Bool
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onConvert: () -> Void
    let onMoveToList: (Int) -> Void
    var onMoveToNewList: (() -> Void)? = nil
    var onCopyToList: ((Int, String) -> Void)? = nil
    var onCopyToNewList: (() -> Void)? = nil
    let onAssign: (String) -> Void
    let onDelete: () -> Void
    var onAskChoreLock: (() -> Void)? = nil
    var inStoreMode: Bool = false

    private var hasMetadata: Bool {
        !(item.quantity ?? "").isEmpty
            || !(item.note ?? "").isEmpty
            || !(item.storeHint ?? "").isEmpty
            || !(item.assignedTo ?? "").isEmpty
            || !(item.aisle ?? "").isEmpty
            || (showStoreBadge && !(item.originStore ?? "").isEmpty)
    }

    var body: some View {
        HStack(spacing: 10) {
            PrecisionCheckbox(
                checked: item.checked,
                size: inStoreMode ? 22 : 18,
                accessibilityText: "Toggle \(item.name)"
            ) {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                onToggle()
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(inStoreMode ? PrecisionType.rowTitle : .subheadline.weight(.medium))
                        .strikethrough(item.checked)
                        .foregroundColor(item.checked ? PaperTheme.muted : PaperTheme.ink)
                        .lineLimit(2)
                    if let qty = item.quantity, !qty.isEmpty {
                        Text(qty.uppercased())
                            .font(PrecisionType.eyebrow)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(PaperTheme.elevated)
                            .foregroundColor(PaperTheme.muted)
                            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(PaperTheme.hairline, lineWidth: 0.75))
                            .cornerRadius(3)
                    }
                }

                if hasMetadata {
                    HStack(spacing: 8) {
                        if let store = effectiveStoreLabel, !store.isEmpty {
                            Text(store.uppercased())
                                .font(PrecisionType.eyebrow)
                                .foregroundColor(PaperTheme.sage)
                        }
                        if !inStoreMode, let aisle = item.aisle, !aisle.isEmpty {
                            Text(aisle.uppercased())
                                .font(PrecisionType.eyebrow)
                                .foregroundColor(PaperTheme.muted)
                        }
                        if let note = item.note, !note.isEmpty {
                            Text(note)
                                .font(.caption2)
                                .foregroundColor(PaperTheme.muted)
                                .lineLimit(1)
                        }
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                onToggle()
            }

            Spacer(minLength: 4)

            if let assignee = item.assignedTo, !assignee.isEmpty {
                Text(assignee.uppercased())
                    .font(PrecisionType.eyebrow)
                    .foregroundColor(PaperTheme.muted)
                    .padding(.trailing, 2)
            }

            PrecisionOverflowMenu(title: item.name) { actionMenuItems }
            .buttonStyle(.plain)
        }
        .padding(.vertical, inStoreMode ? 8 : 4)
        .contextMenu {
            actionMenuItems
        }
    }

    private var effectiveStoreLabel: String? {
        if let hint = item.storeHint, !hint.isEmpty { return hint }
        if showStoreBadge, let orig = item.originStore, !orig.isEmpty { return orig }
        return nil
    }

    @ViewBuilder
    private var actionMenuItems: some View {
        if item.checked {
            Button(action: onToggle) {
                Label("Mark Needed", systemImage: "arrow.uturn.backward")
            }
            Divider()
            Button(role: .destructive, action: onDelete) {
                Label("Delete", systemImage: "trash")
            }
        } else {
            let curAssignee = (item.assignedTo ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            Button(action: onEdit) {
                Label("Edit", systemImage: "pencil")
            }
            Divider()
            Menu {
                ForEach(activeLists.filter { $0.id != item.listId }) { dest in
                    Button {
                        onMoveToList(dest.id)
                    } label: {
                        Label(dest.name, systemImage: "folder")
                    }
                }
                if let onMoveToNewList {
                    if activeLists.contains(where: { $0.id != item.listId }) {
                        Divider()
                    }
                    Button(action: onMoveToNewList) {
                        Label("New List…", systemImage: "folder.badge.plus")
                    }
                }
            } label: {
                Label("Move to List", systemImage: "folder")
            }
            if onCopyToList != nil || onCopyToNewList != nil {
                Menu {
                    if let onCopyToList {
                        ForEach(activeLists.filter { $0.id != item.listId }) { dest in
                            Button {
                                onCopyToList(dest.id, dest.name)
                            } label: {
                                Label(dest.name, systemImage: "doc.on.doc")
                            }
                        }
                    }
                    if let onCopyToNewList {
                        if activeLists.contains(where: { $0.id != item.listId }) {
                            Divider()
                        }
                        Button(action: onCopyToNewList) {
                            Label("New List…", systemImage: "folder.badge.plus")
                        }
                    }
                } label: {
                    Label("Copy to List", systemImage: "doc.on.doc")
                }
            }
            Button(action: onConvert) {
                Label("Make Errand…", systemImage: "arrow.uturn.right.circle")
            }
            Divider()
            Menu {
                if !curAssignee.isEmpty { Button("Anyone") { onAssign("") } }
                if curAssignee != "LocalValue06X" { Button("LocalValue06X") { onAssign("LocalValue06X") } }
                if curAssignee != "LocalValue08X" { Button("LocalValue08X") { onAssign("LocalValue08X") } }
            } label: {
                Label("Assign to", systemImage: "person.2")
            }
            Divider()
            Button(role: .destructive, action: onDelete) {
                Label("Delete", systemImage: "trash")
            }
            if let onAskChoreLock {
                Divider()
                Button(action: onAskChoreLock) {
                    Label("Ask ChoreLock…", systemImage: "wand.and.stars")
                }
            }
        }
    }
}

// MARK: - Shopping Item Editor Sheet

struct ShoppingItemEditorSheet: View {
    @ObservedObject var api: APIClient
    let item: ShoppingItem
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var quantity: String
    @State private var note: String
    @State private var storeHint: String
    @State private var aisle: String
    @State private var category: String
    @State private var assignedTo: String
    @State private var selectedListId: Int

    private let quickStores = ["HEB", "Aldi", "Costco", "Target", "Trader Joe's", "Walmart", "Home Depot"]
    private let quickAisles = ["Produce", "Dairy", "Meat & Deli", "Pantry", "Frozen", "Bakery", "Household", "Pets", "Pharmacy"]

    init(api: APIClient, item: ShoppingItem) {
        self.api = api
        self.item = item
        _name = State(initialValue: item.name)
        _quantity = State(initialValue: item.quantity ?? "")
        _note = State(initialValue: item.note ?? "")
        _storeHint = State(initialValue: item.storeHint ?? "")
        _aisle = State(initialValue: item.aisle ?? "")
        _category = State(initialValue: item.category)
        _assignedTo = State(initialValue: item.assignedTo ?? "")
        _selectedListId = State(initialValue: item.listId)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Item") {
                    TextField("Item name", text: $name)
                    TextField("Quantity (e.g. 2x, 1 gal)", text: $quantity)
                    TextField("Note (brand, backup…)", text: $note, axis: .vertical)
                        .lineLimit(2...4)
                }

                Section("Store & Aisle") {
                    TextField("Store", text: $storeHint)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(quickStores, id: \.self) { st in
                                Button(st) { storeHint = st }
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(storeHint.lowercased() == st.lowercased() ? PaperTheme.accentFill : PaperTheme.elevated)
                                    .foregroundColor(storeHint.lowercased() == st.lowercased() ? PaperTheme.accentInk : PaperTheme.ink)
                                    .cornerRadius(14)
                                    .buttonStyle(.plain)
                            }
                        }
                    }

                    TextField("Aisle / section", text: $aisle)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(quickAisles, id: \.self) { ai in
                                Button(ai) { aisle = ai }
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(aisle.lowercased() == ai.lowercased() ? PaperTheme.sage : PaperTheme.elevated)
                                    .foregroundColor(aisle.lowercased() == ai.lowercased() ? PaperTheme.accentInk : PaperTheme.ink)
                                    .cornerRadius(14)
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                }

                Section("List & Assignee") {
                    if let lists = api.status?.shoppingLists, !lists.isEmpty {
                        Picker("List", selection: $selectedListId) {
                            ForEach(lists) { lst in
                                Text(lst.name).tag(lst.id)
                            }
                        }
                    }
                    Picker("Assigned to", selection: $assignedTo) {
                        Text("Anyone").tag("")
                        Text("LocalValue06X").tag("LocalValue06X")
                        Text("LocalValue08X").tag("LocalValue08X")
                    }
                    .pickerStyle(.segmented)
                }
            }
            .scrollContentBackground(.hidden)
            .background(PaperTheme.canvas.ignoresSafeArea())
            .navigationTitle("Edit Item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        Task {
                            await api.updateShoppingItem(
                                item.id,
                                name: trimmed,
                                quantity: quantity.trimmingCharacters(in: .whitespacesAndNewlines),
                                note: note.trimmingCharacters(in: .whitespacesAndNewlines),
                                storeHint: storeHint.trimmingCharacters(in: .whitespacesAndNewlines),
                                aisle: aisle.trimmingCharacters(in: .whitespacesAndNewlines),
                                category: category,
                                assignedTo: assignedTo,
                                listId: selectedListId
                            )
                            dismiss()
                        }
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

// MARK: - Make Errand Sheet (Focused 1-Purpose Errand / Optional Chore Creator)

struct ConvertShoppingItemSheet: View {
    @ObservedObject var api: APIClient
    let item: ShoppingItem
    @Environment(\.dismiss) private var dismiss

    @State private var countAsChore: Bool = false
    @State private var store: String = ""
    @State private var customTitle: String = ""
    @State private var priority: String = "normal"
    @State private var useDueDate: Bool = true
    @State private var dueDate: Date = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
    @State private var slot: String = "PM"
    @State private var sharedWithLocalValue08X: Bool = false
    @State private var removeFromList: Bool = true

    private let quickStores = ["Aldi", "H-E-B", "Kroger", "Costco", "Target", "Trader Joe's", "Walmart", "Home Depot"]

    private var computedTitle: String {
        let manual = customTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !manual.isEmpty { return manual }
        let st = store.trimmingCharacters(in: .whitespacesAndNewlines)
        return st.isEmpty ? "Get \(item.name)" : "Get \(item.name) from \(st)"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Store") {
                    TextField("Store name (optional)", text: $store)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(quickStores, id: \.self) { st in
                                Button(st) { store = st }
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(store.lowercased() == st.lowercased() ? PaperTheme.accentFill : PaperTheme.elevated)
                                    .foregroundColor(store.lowercased() == st.lowercased() ? PaperTheme.accentInk : PaperTheme.ink)
                                    .cornerRadius(14)
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                }

                Section("Errand Details") {
                    TextField(computedTitle, text: $customTitle)
                    Picker("Priority", selection: $priority) {
                        Text("Urgent").tag("urgent")
                        Text("Important").tag("important")
                        Text("Normal").tag("normal")
                    }
                    .pickerStyle(.segmented)

                    Toggle("Due date", isOn: $useDueDate)
                    if useDueDate {
                        HStack(spacing: 8) {
                            quickDatePill("Today", days: 0)
                            quickDatePill("Tomorrow", days: 1)
                            quickDatePill("Weekend", days: UniversalAddTaskSheet.weekendOffset(from: Date()))
                        }
                        DatePicker("Date", selection: $dueDate, displayedComponents: .date)
                    }

                    Toggle("Count as Chore", isOn: $countAsChore)
                    if countAsChore {
                        HStack(spacing: 8) {
                            ForEach(TimeSlotStyle.allCases, id: \.rawValue) { style in
                                let isSel = slot == style.rawValue
                                Button {
                                    slot = style.rawValue
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: style.icon)
                                            .font(.caption.weight(.semibold))
                                        Text(style.label)
                                            .font(.caption.weight(.bold))
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(isSel ? style.tint : PaperTheme.elevated)
                                    .foregroundColor(isSel ? PaperTheme.accentInk : style.tint)
                                    .cornerRadius(10)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    } else {
                        Toggle("Share with LocalValue08X", isOn: $sharedWithLocalValue08X)
                    }
                }

                Section {
                    Toggle("Remove from shopping list", isOn: $removeFromList)
                }
            }
            .scrollContentBackground(.hidden)
            .background(PaperTheme.canvas.ignoresSafeArea())
            .navigationTitle("Make Errand")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(countAsChore ? "Create Chore" : "Create Errand") {
                        let iso = useDueDate ? isoDate(dueDate) : ""
                        let dueTime = TimeSlotStyle.from(slot).defaultTime
                        let tgt = countAsChore ? "chore" : "life"
                        Task {
                            let res = await api.convertShoppingItem(
                                item.id,
                                target: tgt,
                                title: computedTitle,
                                store: store.trimmingCharacters(in: .whitespacesAndNewlines),
                                dueDate: iso,
                                dueTime: dueTime,
                                slot: slot,
                                priority: priority,
                                sharedWithLocalValue08X: sharedWithLocalValue08X,
                                removeFromList: removeFromList,
                                targetListId: nil
                            )
                            if res.didSucceedOrQueue {
                                dismiss()
                            }
                        }
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private func quickDatePill(_ label: String, days: Int) -> some View {
        Button(label) {
            dueDate = Calendar.current.date(byAdding: .day, value: days, to: Date()) ?? Date()
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(PaperTheme.elevated)
        .foregroundColor(PaperTheme.ink)
        .cornerRadius(12)
        .buttonStyle(.plain)
    }

    private func isoDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: date)
    }
}

// MARK: - 1-Tap Recent / Staples Bar for Shopping

struct ShoppingStaplesBar: View {
    let staples: [ShoppingStaple]
    let onTapStaple: (ShoppingStaple) -> Void

    var body: some View {
        if !staples.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("STAPLES")
                    .font(PrecisionType.eyebrow)
                    .tracking(0.8)
                    .foregroundColor(PaperTheme.muted)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(staples.prefix(14)) { st in
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                onTapStaple(st)
                            } label: {
                                HStack(spacing: 4) {
                                    Text("+")
                                        .font(PrecisionType.monoSmall.weight(.bold))
                                    Text(st.name.uppercased())
                                        .font(PrecisionType.monoSmall)
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(PaperTheme.elevated)
                                .foregroundColor(PaperTheme.ink)
                                .overlay(RoundedRectangle(cornerRadius: 4).stroke(PaperTheme.hairline, lineWidth: 1))
                                .cornerRadius(4)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Selective Recipe Ingredients to Groceries Sheet

struct SelectiveRecipeIngredientsSheet: View {
    @ObservedObject var api: APIClient
    let recipe: Recipe
    @Environment(\.dismiss) private var dismiss

    @State private var selectedIndices: Set<Int> = []
    @State private var targetListId: Int = 0
    @State private var scale: Double = 1.0

    private let pantryKeywords = ["salt", "black pepper", "water", "olive oil", "vegetable oil", "cooking spray"]

    var body: some View {
        NavigationStack {
            List {
                Section("Scale & Destination") {
                    Picker("Servings scale", selection: $scale) {
                        Text("0.5×").tag(0.5)
                        Text("1×").tag(1.0)
                        Text("2×").tag(2.0)
                    }
                    .pickerStyle(.segmented)

                    if let lists = api.status?.shoppingLists, !lists.isEmpty {
                        Picker("Add to list", selection: $targetListId) {
                            ForEach(lists) { lst in
                                Text(lst.name).tag(lst.id)
                            }
                        }
                    }
                }

                Section {
                    ForEach(Array(recipe.ingredients.enumerated()), id: \.offset) { idx, ing in
                        let isSel = selectedIndices.contains(idx)
                        Button {
                            if isSel { selectedIndices.remove(idx) } else { selectedIndices.insert(idx) }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: isSel ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(isSel ? PaperTheme.sage : PaperTheme.muted)
                                Text(scaledIngredient(ing))
                                    .foregroundColor(isSel ? PaperTheme.ink : PaperTheme.muted)
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("Pick Missing Ingredients (\(selectedIndices.count)/\(recipe.ingredients.count))")
                        Spacer()
                        Button(selectedIndices.count == recipe.ingredients.count ? "None" : "All") {
                            if selectedIndices.count == recipe.ingredients.count {
                                selectedIndices.removeAll()
                            } else {
                                selectedIndices = Set(recipe.ingredients.indices)
                            }
                        }
                        .font(.caption.weight(.semibold))
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(PaperTheme.canvas.ignoresSafeArea())
            .navigationTitle("Add to Shopping")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                if targetListId == 0 {
                    targetListId = api.status?.shoppingLists.first?.id ?? 0
                }
                if selectedIndices.isEmpty {
                    for (idx, ing) in recipe.ingredients.enumerated() {
                        let low = ing.lowercased()
                        let isPantry = pantryKeywords.contains { low.contains($0) }
                        if !isPantry { selectedIndices.insert(idx) }
                    }
                    if selectedIndices.isEmpty {
                        selectedIndices = Set(recipe.ingredients.indices)
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add (\(selectedIndices.count))") {
                        let chosen = recipe.ingredients.enumerated()
                            .filter { selectedIndices.contains($0.offset) }
                            .map { scaledIngredient($0.element) }
                        guard !chosen.isEmpty else { return }
                        Task {
                            await api.addSelectedRecipeIngredientsToGroceries(recipe.id, ingredients: chosen, listId: targetListId > 0 ? targetListId : nil)
                            dismiss()
                        }
                    }
                    .disabled(selectedIndices.isEmpty)
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private func scaledIngredient(_ raw: String) -> String {
        if scale == 1.0 { return raw }
        let label = scale == 0.5 ? "½× " : "2× "
        return label + raw
    }
}

// MARK: - Recipe Editor Sheet

struct RecipeEditorSheet: View {
    @ObservedObject var api: APIClient
    let recipe: Recipe
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var servings: String
    @State private var prepTime: String
    @State private var ingredientsText: String
    @State private var stepsText: String

    init(api: APIClient, recipe: Recipe) {
        self.api = api
        self.recipe = recipe
        _title = State(initialValue: recipe.title)
        _servings = State(initialValue: recipe.servings)
        _prepTime = State(initialValue: recipe.prepTime)
        _ingredientsText = State(initialValue: recipe.ingredients.joined(separator: "\n"))
        _stepsText = State(initialValue: recipe.steps.joined(separator: "\n"))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Info") {
                    TextField("Title", text: $title)
                    TextField("Servings", text: $servings)
                    TextField("Prep time", text: $prepTime)
                }
                Section("Ingredients (one per line)") {
                    TextEditor(text: $ingredientsText)
                        .frame(minHeight: 120)
                }
                Section("Steps (one per line)") {
                    TextEditor(text: $stepsText)
                        .frame(minHeight: 140)
                }
            }
            .scrollContentBackground(.hidden)
            .background(PaperTheme.canvas.ignoresSafeArea())
            .navigationTitle("Edit Recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let ings = ingredientsText.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                        let steps = stepsText.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                        Task {
                            await api.updateRecipe(recipe.id, title: title, servings: servings, prepTime: prepTime, ingredients: ings, steps: steps)
                            dismiss()
                        }
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

// MARK: - Full Life Task (Todo) Editor + Subtasks Checklist Sheet

struct TodoEditorSheet: View {
    @ObservedObject var api: APIClient
    let todo: TodoItem
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var notes: String
    @State private var useDueDate: Bool
    @State private var dueDate: Date
    @State private var dueTime: String
    @State private var priority: String
    @State private var sharedWithLocalValue08X: Bool
    @State private var newSubtask: String = ""
    @State private var isSavingSnooze: Bool = false

    init(api: APIClient, todo: TodoItem) {
        self.api = api
        self.todo = todo
        _title = State(initialValue: todo.title)
        _notes = State(initialValue: todo.notes)
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        if let parsed = f.date(from: String(todo.dueDate.prefix(10))) {
            _useDueDate = State(initialValue: true)
            _dueDate = State(initialValue: parsed)
        } else {
            _useDueDate = State(initialValue: false)
            _dueDate = State(initialValue: Date())
        }
        _dueTime = State(initialValue: todo.dueTime ?? "")
        _priority = State(initialValue: todo.priority ?? "normal")
        _sharedWithLocalValue08X = State(initialValue: todo.sharedWithLocalValue08X ?? false)
    }

    private var liveTodo: TodoItem {
        if let found = api.status?.todos?.first(where: { $0.id == todo.id }) { return found }
        if let found = api.status?.triage?.todos?.first(where: { $0.id == todo.id }) { return found }
        return todo
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Task") {
                    TextField("Title", text: $title)
                    TextField("Notes", text: $notes, axis: .vertical)
                        .lineLimit(2...5)
                    Picker("Priority", selection: $priority) {
                        Text("Urgent").tag("urgent")
                        Text("Important").tag("important")
                        Text("Normal").tag("normal")
                    }
                    .pickerStyle(.segmented)
                    Toggle("Share with LocalValue08X", isOn: $sharedWithLocalValue08X)
                }

                Section("Schedule") {
                    Toggle("Has due date", isOn: $useDueDate)
                    if useDueDate {
                        DatePicker("Due date", selection: $dueDate, displayedComponents: .date)
                        TextField("Time (HH:MM, optional)", text: $dueTime)
                    }
                }

                Section("Checklist Steps") {
                    ForEach(liveTodo.subtasks ?? []) { sub in
                        HStack(spacing: 10) {
                            Button {
                                Task { await api.toggleTodoSubtask(sub.id) }
                            } label: {
                                Image(systemName: sub.done ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(sub.done ? PaperTheme.sage : PaperTheme.muted)
                            }
                            .buttonStyle(.plain)
                            Text(sub.title)
                                .strikethrough(sub.done)
                                .foregroundColor(sub.done ? PaperTheme.muted : PaperTheme.ink)
                            Spacer()
                            Button(role: .destructive) {
                                Task { await api.deleteTodoSubtask(sub.id) }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(PaperTheme.muted)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    HStack {
                        TextField("Add step…", text: $newSubtask)
                            .onSubmit { addStep() }
                        Button("Add") { addStep() }
                            .disabled(newSubtask.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(PaperTheme.canvas.ignoresSafeArea())
            .navigationTitle("Edit Life Task")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            let res = await savePendingEdits()
                            if res.didSucceedOrQueue {
                                dismiss()
                            }
                        }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSavingSnooze)
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private func quickSnoozeButton(_ label: String, icon: String, preset: String, tint: Color) -> some View {
        Button {
            Task { await saveAndSnooze(preset: preset) }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption2.weight(.semibold))
                Text(label)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundColor(tint)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(tint.opacity(0.14))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(tint.opacity(0.28), lineWidth: 1))
            .cornerRadius(10)
        }
        .buttonStyle(.plain)
    }

    private func savePendingEdits() async -> MutationResult {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        let iso = useDueDate ? f.string(from: dueDate) : ""
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let safeTitle = trimmedTitle.isEmpty ? todo.title : trimmedTitle
        return await api.updateTodoFull(
            todo.id,
            title: safeTitle,
            notes: notes,
            dueDate: iso,
            dueTime: dueTime.trimmingCharacters(in: .whitespacesAndNewlines),
            priority: priority,
            sharedWithLocalValue08X: sharedWithLocalValue08X
        )
    }

    private func saveAndSnooze(preset: String) async {
        guard !isSavingSnooze else { return }
        isSavingSnooze = true
        defer { isSavingSnooze = false }
        let saveRes = await savePendingEdits()
        guard saveRes.didSucceedOrQueue else { return }
        let snoozeRes = await api.snoozeTodo(todo.id, preset: preset)
        if snoozeRes.didSucceedOrQueue {
            dismiss()
        }
    }

    private func addStep() {
        let txt = newSubtask.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !txt.isEmpty else { return }
        newSubtask = ""
        Task { await api.addTodoSubtask(todo.id, title: txt) }
    }
}

// MARK: - Context-Aware Dashboard Strip

struct DashboardContextStrip: View {
    let status: StatusResponse
    let activeStoreName: String?
    let onOpenChores: () -> Void
    let onOpenJournal: () -> Void
    let onOpenSorting: () -> Void
    let onOpenShopping: () -> Void

    private var hour: Int { Calendar.current.component(.hour, from: Date()) }

    private var headline: (icon: String, tint: Color, title: String, detail: String, cta: String?, action: () -> Void) {
        if let store = activeStoreName, !store.isEmpty {
            let match = StoreMatcher.match(storeName: store, in: status)
            let openCount = match.totalCount
            return ("bag.fill", PaperTheme.sage, "Near \(store)", "\(openCount) open item\(openCount == 1 ? "" : "s")", "Open List", onOpenShopping)
        }
        let nowSec = Int(Date().timeIntervalSince1970)
        if let until = status.score?.sweepUntil, until > nowSec {
            let rem = max(1, (until - nowSec + 59) / 60)
            return ("timer", PaperTheme.accent, "Clutter Sweep", "\(rem) min left", "Chores", onOpenChores)
        }
        let jNights = status.score?.journalThisWeek ?? 0
        let overdueJournal = !(status.journal.overdueDate ?? "").isEmpty
        let journalStillRequired = overdueJournal || (jNights < 4)
        if (overdueJournal || hour >= 19) && journalStillRequired && status.journal.today.wordCount < 30 {
            let left = max(1, 4 - jNights)
            let detail = overdueJournal
                ? "Overdue entry · tap to finish"
                : "\(left) night\(left == 1 ? "" : "s") left this week"
            return ("moon.stars.fill", PaperTheme.twilight, "Journal", detail, "Write", onOpenJournal)
        }
        let remChores = status.chores.filter { $0.dueToday && !$0.completedToday }
        if let first = remChores.first {
            return ("sunrise.fill", PaperTheme.accent, "Next: \(first.title)", "\(remChores.count) remaining today", "Chores", onOpenChores)
        }
        let doneToday = status.chores.filter { $0.completedToday }.count
        let doneDetail = doneToday > 0
            ? "\(doneToday) task\(doneToday == 1 ? "" : "s") completed today"
            : "Everything for today is done"
        return ("checkmark.seal.fill", PaperTheme.sage, "You're all caught up", doneDetail, nil, onOpenChores)
    }

    var body: some View {
        let info = headline
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                AppIconBadge(systemName: info.icon, tint: info.tint, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(info.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(PaperTheme.ink)
                        .lineLimit(1)
                    Text(info.detail)
                        .font(.caption)
                        .foregroundColor(PaperTheme.muted)
                        .lineLimit(2)
                }
                Spacer(minLength: 4)
                if let cta = info.cta {
                    Button(cta, action: info.action)
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(PaperTheme.accentFill)
                        .foregroundColor(PaperTheme.accentInk)
                        .clipShape(Capsule())
                        .buttonStyle(GlassPressButtonStyle())
                }
            }
        }
        .padding(14)
        .liquidGlassCard(cornerRadius: 18)
    }
}

// MARK: - Live Natural-Language Parser & Preview Chips for Life Quick-Add

struct ParsedNaturalTodo: Equatable {
    let cleanTitle: String
    let dueDateISO: String
    let dueDateLabel: String
    let dueTime24: String
    let dueTimeLabel: String
    let priority: String // "", "urgent", "important", "normal"
    let sharedWithLocalValue08X: Bool

    var hasParsedTokens: Bool {
        !dueDateISO.isEmpty || !dueTime24.isEmpty || !priority.isEmpty || sharedWithLocalValue08X
    }
}

enum NaturalTodoParser {
    private static let isoFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar.current
        f.timeZone = TimeZone.current
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let shortDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar.current
        f.timeZone = TimeZone.current
        f.dateFormat = "EEE, MMM d"
        return f
    }()

    static func parse(_ raw: String, today: Date = Date()) -> ParsedNaturalTodo {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            return ParsedNaturalTodo(cleanTitle: "", dueDateISO: "", dueDateLabel: "", dueTime24: "", dueTimeLabel: "", priority: "", sharedWithLocalValue08X: false)
        }

        let cal = Calendar.current
        var priority = ""
        var shared = false
        var dueDateISO = ""
        var dueDateLabel = ""
        var dueTime24 = ""
        var dueTimeLabel = ""

        // 1. Priority tags: !urgent / !! / !important / !high / !normal / !low
        if replaceFirst(in: &text, pattern: #"(?:^|\s)(!urgent|!!)(?=\s|$)"#) != nil {
            priority = "urgent"
        } else if replaceFirst(in: &text, pattern: #"(?:^|\s)(!important|!high)(?=\s|$)"#) != nil {
            priority = "important"
        } else if replaceFirst(in: &text, pattern: #"(?:^|\s)(!normal|!low)(?=\s|$)"#) != nil {
            priority = "normal"
        }

        // 2. Shared tags: @shared / @LocalValue09X
        if replaceFirst(in: &text, pattern: #"(?:^|\s)@(shared|LocalValue09X)(?=\s|$)"#) != nil {
            shared = true
        }

        // 3. Explicit 12h time (5pm, 5:30pm) or 24h time (14:30)
        let time12Pattern = #"(?:^|\s)(\d{1,2})(?::(\d{2}))?\s*(am|pm)(?=\s|$)"#
        if let groups = matchFirst(in: text, pattern: time12Pattern),
           groups.count >= 4,
           let rawHour = Int(groups[1]),
           (1...12).contains(rawHour),
           let minute = groups[2].isEmpty ? 0 : Int(groups[2]),
           (0...59).contains(minute) {
            _ = replaceFirst(in: &text, pattern: time12Pattern)
            let ampm = groups[3].lowercased()
            var hour = rawHour
            if ampm == "pm" && hour < 12 { hour += 12 }
            else if ampm == "am" && hour == 12 { hour = 0 }
            dueTime24 = String(format: "%02d:%02d", hour, minute)
            dueTimeLabel = format12h(hour: hour, minute: minute)
        } else if let groups = replaceFirst(in: &text, pattern: #"(?:^|\s)([01]?\d|2[0-3]):([0-5]\d)(?=\s|$)"#),
                  groups.count >= 3,
                  let hour = Int(groups[1]),
                  let minute = Int(groups[2]) {
            dueTime24 = String(format: "%02d:%02d", hour, minute)
            dueTimeLabel = format12h(hour: hour, minute: minute)
        }

        // Handle "tonight" independently so "call mom tonight 8pm" gets both today's date and 8pm.
        if replaceFirst(in: &text, pattern: #"(?:^|\s)tonight(?=\s|$)"#) != nil {
            dueDateISO = isoFormatter.string(from: today)
            dueDateLabel = "Tonight"
            if dueTime24.isEmpty {
                dueTime24 = "19:00"
                dueTimeLabel = "7 PM"
            }
        }

        // 4. Relative & explicit date tokens (strictly matches server: never eats bare "Mon" or bare "weekend" from prose!)
        if dueDateISO.isEmpty {
            if let groups = matchFirst(in: text, pattern: #"(?:^|\s)(\d{4}-\d{2}-\d{2})(?=\s|$)"#),
               groups.count >= 2,
               let dt = isoFormatter.date(from: groups[1]),
               isoFormatter.string(from: dt) == groups[1] {
                _ = replaceFirst(in: &text, pattern: #"(?:^|\s)(\d{4}-\d{2}-\d{2})(?=\s|$)"#)
                dueDateISO = groups[1]
                dueDateLabel = shortDateFormatter.string(from: dt)
            } else if replaceFirst(in: &text, pattern: #"(?:^|\s)today(?=\s|$)"#) != nil {
                dueDateISO = isoFormatter.string(from: today)
                dueDateLabel = "Today"
            } else if replaceFirst(in: &text, pattern: #"(?:^|\s)(tomorrow|tmrw|tmr)(?=\s|$)"#) != nil {
                let d = cal.date(byAdding: .day, value: 1, to: today) ?? today
                dueDateISO = isoFormatter.string(from: d)
                dueDateLabel = "Tomorrow"
            } else if replaceFirst(in: &text, pattern: #"(?:^|\s)this\s+weekend(?=\s|$)"#) != nil {
                let d = UniversalAddTaskSheet.smartWeekendDate(from: today)
                dueDateISO = isoFormatter.string(from: d)
                dueDateLabel = "Weekend"
            } else if replaceFirst(in: &text, pattern: #"(?:^|\s)next\s+week(?=\s|$)"#) != nil {
                let wd = (cal.component(.weekday, from: today) + 5) % 7
                let delta = 7 - wd
                let d = cal.date(byAdding: .day, value: delta, to: today) ?? today
                dueDateISO = isoFormatter.string(from: d)
                dueDateLabel = "Next week"
            } else if let groups = replaceFirst(
                in: &text,
                pattern: #"(?:^|\s)(?:on|due)\s+(mon(?:day)?|tue(?:s(?:day)?)?|wed(?:nesday)?|thu(?:r(?:s(?:day)?)?)?|fri(?:day)?|sat(?:urday)?|sun(?:day)?)(?=\s|$)"#
            ), groups.count >= 2 {
                let wdMap: [String: Int] = [
                    "mon": 0, "monday": 0, "tue": 1, "tues": 1, "tuesday": 1,
                    "wed": 2, "wednesday": 2, "thu": 3, "thur": 3, "thurs": 3, "thursday": 3,
                    "fri": 4, "friday": 4, "sat": 5, "saturday": 5, "sun": 6, "sunday": 6,
                ]
                if let targetWd = wdMap[groups[1].lowercased()] {
                    let todayWd = (cal.component(.weekday, from: today) + 5) % 7
                    var delta = (targetWd - todayWd + 7) % 7
                    if delta == 0 { delta = 7 }
                    let d = cal.date(byAdding: .day, value: delta, to: today) ?? today
                    dueDateISO = isoFormatter.string(from: d)
                    dueDateLabel = shortDateFormatter.string(from: d)
                }
            }
        }

        let collapsed = text
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,.-"))

        return ParsedNaturalTodo(
            cleanTitle: collapsed.isEmpty ? raw.trimmingCharacters(in: .whitespacesAndNewlines) : collapsed,
            dueDateISO: dueDateISO,
            dueDateLabel: dueDateLabel,
            dueTime24: dueTime24,
            dueTimeLabel: dueTimeLabel,
            priority: priority,
            sharedWithLocalValue08X: shared
        )
    }

    private static func format12h(hour: Int, minute: Int) -> String {
        let period = hour >= 12 ? "PM" : "AM"
        let h12 = hour % 12 == 0 ? 12 : hour % 12
        return minute == 0 ? "\(h12) \(period)" : String(format: "%d:%02d %@", h12, minute, period)
    }

    private static func matchFirst(in text: String, pattern: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        guard let match = regex.firstMatch(in: text, options: [], range: range) else { return nil }
        var groups: [String] = []
        for idx in 0..<match.numberOfRanges {
            let r = match.range(at: idx)
            groups.append(r.location != NSNotFound ? ns.substring(with: r) : "")
        }
        return groups
    }

    private static func replaceFirst(in text: inout String, pattern: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        guard let match = regex.firstMatch(in: text, options: [], range: range) else { return nil }
        var groups: [String] = []
        for idx in 0..<match.numberOfRanges {
            let r = match.range(at: idx)
            if r.location != NSNotFound {
                groups.append(ns.substring(with: r))
            } else {
                groups.append("")
            }
        }
        text = ns.replacingCharacters(in: match.range, with: " ")
        return groups
    }
}

struct NaturalTodoPreviewStrip: View {
    let parsed: ParsedNaturalTodo
    let onQuickSave: () -> Void
    let onSaveAsChore: () -> Void

    var body: some View {
        if parsed.hasParsedTokens {
            VStack(alignment: .leading, spacing: 6) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        if !parsed.dueDateLabel.isEmpty {
                            MetadataPill(text: parsed.dueDateLabel, icon: "calendar", tint: PaperTheme.accent)
                        }
                        if !parsed.dueTimeLabel.isEmpty {
                            MetadataPill(text: parsed.dueTimeLabel, icon: "clock.fill", tint: PaperTheme.amber)
                        }
                        if !parsed.priority.isEmpty {
                            let isUrgent = parsed.priority == "urgent"
                            let isImportant = parsed.priority == "important"
                            MetadataPill(
                                text: isUrgent ? "Urgent" : (isImportant ? "Important" : "Normal"),
                                icon: isUrgent ? "flame.fill" : (isImportant ? "flag.fill" : "clock.fill"),
                                tint: isUrgent ? PaperTheme.crimson : (isImportant ? PaperTheme.amber : PaperTheme.muted)
                            )
                        }
                        if parsed.sharedWithLocalValue08X {
                            MetadataPill(text: "Shared", icon: "person.2.fill", tint: PaperTheme.sage)
                        }
                    }
                }

                HStack(spacing: 8) {
                    Text("\"\(parsed.cleanTitle)\"")
                        .font(.caption.weight(.medium))
                        .foregroundColor(PaperTheme.muted)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Button(action: onSaveAsChore) {
                        Text("As Chore")
                            .font(.caption2.weight(.semibold))
                            .foregroundColor(PaperTheme.muted)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(PaperTheme.elevated)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Button(action: onQuickSave) {
                        Label("Add", systemImage: "arrow.up.circle.fill")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(PaperTheme.accentInk)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(PaperTheme.accentFill)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .liquidGlassCard(cornerRadius: 14, tint: PaperTheme.accent)
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }
}

// MARK: - Completed Life Tasks Full History Sheet (Searchable + Grouped by Completion Date)

struct CompletedLifeHistorySheet: View {
    @ObservedObject var api: APIClient
    @Environment(\.dismiss) private var dismiss
    @State private var query: String = ""

    private var completedTodos: [TodoItem] {
        let all = (api.status?.todos ?? []).filter(\.done)
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = q.isEmpty ? all : all.filter {
            $0.title.lowercased().contains(q) || $0.notes.lowercased().contains(q)
        }
        return filtered.sorted { ($0.completedAt ?? "") > ($1.completedAt ?? "") }
    }

    private var grouped: [(key: String, label: String, items: [TodoItem])] {
        var buckets: [String: [TodoItem]] = [:]
        for t in completedTodos {
            let dayKey = String((t.completedAt ?? "").prefix(10))
            let k = dayKey.count == 10 ? dayKey : "0000-00-00"
            buckets[k, default: []].append(t)
        }
        return buckets.keys.sorted(by: >).map { k in
            let lbl = (k == "0000-00-00") ? "Earlier" : DateLabelHelper.prettyDate(iso: k)
            return (key: k, label: lbl, items: buckets[k] ?? [])
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if grouped.isEmpty {
                    Text(query.isEmpty ? "No completed tasks yet" : "No results")
                        .font(.subheadline)
                        .foregroundColor(PaperTheme.muted)
                } else {
                    ForEach(grouped, id: \.key) { section in
                        Section(section.label) {
                            ForEach(section.items) { item in
                                HStack(spacing: 10) {
                                    Button {
                                        Task { await api.toggleTodo(item.id) }
                                    } label: {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(PaperTheme.sage)
                                    }
                                    .buttonStyle(.plain)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title)
                                            .font(.subheadline)
                                            .strikethrough()
                                            .foregroundColor(PaperTheme.muted)
                                        if !item.notes.isEmpty {
                                            Text(item.notes)
                                                .font(.caption)
                                                .foregroundColor(PaperTheme.muted)
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer()
                                }
                                .contextMenu {
                                    Button { Task { await api.duplicateTodo(item.id) } } label: {
                                        Label("Duplicate", systemImage: "plus.square.on.square")
                                    }
                                    Divider()
                                    Button(role: .destructive) {
                                        api.deleteTodoWithUndo(item)
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Search completed tasks…")
            .scrollContentBackground(.hidden)
            .background(PaperTheme.canvas.ignoresSafeArea())
            .navigationTitle("Completed History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
