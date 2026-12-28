import EventKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Shopping (Unified 2-Column Card Grid matching Recipes, Maintenance & Shared Lists)

struct ShoppingDestination: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String?
    let icon: String
    let accentHex: String
    let listId: Int
    let categoryFilter: String? // "food" | "household" | nil (whole list)
    let isDeletable: Bool
}

struct ShoppingView: View {
    @ObservedObject var api: APIClient
    @Binding var shopFilter: String
    let activeStoreName: String?

    @State private var showNewListAlert = false
    @State private var newListName = ""
    @State private var pendingDeleteList: ShoppingList? = nil
    @State private var askContext: AssistantContext? = nil
    @Environment(\.openURL) private var openURL
    @Environment(\.pixelLength) private var pixel

    private let columns = [
        GridItem(.flexible(), spacing: 0),
        GridItem(.flexible(), spacing: 0),
    ]

    private var mainList: ShoppingList? {
        api.status?.shoppingLists.first(where: { !$0.isTemporary }) ?? api.status?.shoppingLists.first
    }

    private var destinations: [ShoppingDestination] {
        let lists = api.status?.shoppingLists ?? []
        var cards: [ShoppingDestination] = []
        if let main = mainList {
            cards.append(ShoppingDestination(
                id: "builtin-food-\(main.id)",
                title: "Grocery",
                subtitle: nil,
                icon: "carrot.fill",
                accentHex: "sage",
                listId: main.id,
                categoryFilter: "food",
                isDeletable: false
            ))
            cards.append(ShoppingDestination(
                id: "builtin-misc-\(main.id)",
                title: "Misc.",
                subtitle: nil,
                icon: "shippingbox.fill",
                accentHex: "dustyBlue",
                listId: main.id,
                categoryFilter: "household",
                isDeletable: false
            ))
        }
        let extraLists = lists.filter { $0.id != mainList?.id }
        for lst in extraLists {
            let sub = (lst.canonicalStore ?? "").isEmpty ? nil : lst.canonicalStore
            cards.append(ShoppingDestination(
                id: "list-\(lst.id)",
                title: lst.name,
                subtitle: sub,
                icon: "bag.fill",
                accentHex: "terracotta",
                listId: lst.id,
                categoryFilter: nil,
                isDeletable: true
            ))
        }
        return cards
    }

    private func items(for dest: ShoppingDestination) -> [ShoppingItem] {
        guard let lst = api.status?.shoppingLists.first(where: { $0.id == dest.listId }) else { return [] }
        let raw: [ShoppingItem]
        if dest.categoryFilter == "food" {
            raw = lst.items.filter { $0.category == "food" }
        } else if dest.categoryFilter == "household" {
            raw = lst.items.filter { $0.category != "food" }
        } else {
            raw = lst.items
        }
        return raw.sorted { !$0.checked && $1.checked }
    }

    private func accentColor(for key: String) -> Color {
        switch key {
        case "sage": return PaperTheme.sage
        case "dustyBlue": return PaperTheme.dustyBlue
        default: return PaperTheme.terracotta
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let store = activeStoreName, !store.isEmpty {
                    let storeMatch = api.status.map { StoreMatcher.match(storeName: store, in: $0) }
                    let matchedDest = storeMatch?.primaryListId.flatMap { pid in
                        destinations.first(where: { $0.listId == pid })
                    }
                    let countLabel = "\(storeMatch?.totalCount ?? 0) ITEM\(storeMatch?.totalCount == 1 ? "" : "S")"
                    if let dest = matchedDest {
                        NavigationLink {
                            ShoppingListDetailView(api: api, destination: dest, activeStoreName: activeStoreName)
                        } label: {
                            HStack(spacing: 8) {
                                PrecisionLED(color: PaperTheme.sage)
                                Text("AT \(store.uppercased()) · \(countLabel)")
                                    .font(PrecisionType.monoSmall.weight(.bold))
                                    .tracking(0.5)
                                    .foregroundColor(PaperTheme.ink)
                                Spacer(minLength: 4)
                                Image(systemName: "chevron.right")
                                    .font(.caption2.weight(.bold))
                                    .foregroundColor(PaperTheme.muted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(PaperTheme.elevated)
                            .overlay(alignment: .bottom) { PaperTheme.hairline.frame(height: pixel) }
                        }
                        .buttonStyle(.plain)
                    } else {
                        HStack(spacing: 8) {
                            PrecisionLED(color: PaperTheme.sage)
                            Text("AT \(store.uppercased()) · \(countLabel)")
                                .font(PrecisionType.monoSmall.weight(.bold))
                                .tracking(0.5)
                                .foregroundColor(PaperTheme.ink)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(PaperTheme.elevated)
                        .overlay(alignment: .bottom) { PaperTheme.hairline.frame(height: pixel) }
                    }
                }

                LazyVGrid(columns: columns, spacing: 0) {
                    ForEach(Array(destinations.enumerated()), id: \.element.id) { idx, dest in
                        let allItems = items(for: dest)
                        let openItems = allItems.filter { !$0.checked }
                        let isMatchedActive: Bool = {
                            guard let store = activeStoreName, !store.isEmpty else { return false }
                            return StoreMatcher.namesMatch(dest.title, store)
                        }()
                        let readoutText = openItems.isEmpty
                            ? "ALL CLEAR"
                            : "\(openItems.count) OPEN ITEM\(openItems.count == 1 ? "" : "S")"

                        NavigationLink {
                            ShoppingListDetailView(api: api, destination: dest, activeStoreName: activeStoreName)
                        } label: {
                            PrecisionHairlineCell(showRightDivider: idx % 2 == 0, showBottomDivider: true) {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 6) {
                                        Text(dest.title.uppercased())
                                            .font(PrecisionType.monoReadout.weight(.bold))
                                            .tracking(0.6)
                                            .foregroundColor(PaperTheme.ink)
                                            .lineLimit(1)
                                        Spacer(minLength: 0)
                                        if isMatchedActive {
                                            PrecisionLED(color: PaperTheme.sage)
                                        }
                                    }
                                    Text(readoutText)
                                        .font(PrecisionType.monoSmall)
                                        .foregroundColor(PaperTheme.muted)
                                        .lineLimit(1)
                                    if !openItems.isEmpty {
                                        Text(openItems.prefix(2).map(\.name).joined(separator: " · "))
                                            .font(.caption2)
                                            .foregroundColor(PaperTheme.muted.opacity(0.85))
                                            .lineLimit(1)
                                    }
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            if dest.isDeletable,
                               let listObj = api.status?.shoppingLists.first(where: { $0.id == dest.listId }) {
                                Button(role: .destructive) {
                                    pendingDeleteList = listObj
                                } label: {
                                    Label("Delete List", systemImage: "trash")
                                }
                            }
                        }
                    }

                    // + New List hairline cell
                    Button {
                        newListName = ""
                        showNewListAlert = true
                    } label: {
                        PrecisionHairlineCell(showRightDivider: destinations.count % 2 == 0, showBottomDivider: true) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("+ NEW LIST")
                                    .font(PrecisionType.monoReadout.weight(.bold))
                                    .tracking(0.6)
                                    .foregroundColor(PaperTheme.ink)
                                Text("CREATE STORE LIST")
                                    .font(PrecisionType.monoSmall)
                                    .foregroundColor(PaperTheme.muted)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .destinationPaper(.shopping)
        .navigationTitle("Shopping")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    askContext = AssistantContext(kind: "global", itemId: nil, label: "")
                } label: {
                    Image(systemName: "wand.and.stars")
                        .foregroundColor(PaperTheme.accent)
                }

                Button {
                    let raw = (api.status?.contacts.LocalValue09XFacetime ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let cleaned = raw.contains("@") ? raw : raw.filter { $0.isNumber || $0 == "+" }
                    if !cleaned.isEmpty, let url = URL(string: "facetime:\(cleaned)") {
                        openURL(url)
                    } else {
                        api.infoBanner = "Add LocalValue08X's phone number or Apple ID in Settings → Contacts."
                    }
                } label: {
                    Image(systemName: "video.fill")
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(PaperTheme.completionFill)
                        .clipShape(Capsule())
                }
            }
        }
        .sheet(item: $askContext) { ctx in
            AskChoreLockSheet(api: api, context: ctx)
        }
        .alert("New List", isPresented: $showNewListAlert) {
            TextField("e.g. H-E-B, Kroger, Costco", text: $newListName)
            Button("Cancel", role: .cancel) {}
            Button("Create") {
                let name = newListName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                Task { await api.createShoppingList(name: name, autoClear: false) }
            }
        }
        .alert("Delete \(pendingDeleteList?.name ?? "List")?", isPresented: Binding(
            get: { pendingDeleteList != nil },
            set: { if !$0 { pendingDeleteList = nil } }
        )) {
            Button("Delete", role: .destructive) {
                if let l = pendingDeleteList { Task { await api.deleteTempList(l.id) } }
                pendingDeleteList = nil
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct ShoppingListDetailView: View {
    @ObservedObject var api: APIClient
    let destination: ShoppingDestination
    let activeStoreName: String?

    @State private var newItemText = ""
    @State private var inStoreMode = false
    @State private var showWrapUpSheet = false
    @State private var editingItem: ShoppingItem? = nil
    @State private var convertingItem: ShoppingItem? = nil
    @State private var newListPromptItem: ShoppingItem? = nil
    @State private var newListPromptCopyMode = false
    @State private var newListPromptName = ""
    @State private var askContext: AssistantContext? = nil
    @Environment(\.pixelLength) private var pixel

    private var listItems: [ShoppingItem] {
        guard let lst = api.status?.shoppingLists.first(where: { $0.id == destination.listId }) else { return [] }
        let raw: [ShoppingItem]
        if destination.categoryFilter == "food" {
            raw = lst.items.filter { $0.category == "food" }
        } else if destination.categoryFilter == "household" {
            raw = lst.items.filter { $0.category != "food" }
        } else {
            raw = lst.items
        }
        return raw.sorted { !$0.checked && $1.checked }
    }

    private var defaultCategory: String {
        destination.categoryFilter ?? "food"
    }

    var body: some View {
        let openItems = listItems.filter { !$0.checked }
        let checkedItems = listItems.filter(\.checked)
        let aisleGroups = groupedByAisle(openItems)

        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if inStoreMode || !(activeStoreName ?? "").isEmpty {
                    let storeTitle = (activeStoreName ?? "").isEmpty
                        ? "IN-STORE MODE · LIVE SYNC WITH LocalValue10X"
                        : "AT \((activeStoreName ?? "").uppercased()) · LIVE SYNC WITH LocalValue10X"
                    HStack(spacing: 8) {
                        PrecisionLED(color: PaperTheme.sage)
                        Text(storeTitle)
                            .font(PrecisionType.monoSmall.weight(.bold))
                            .tracking(0.5)
                            .foregroundColor(PaperTheme.ink)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(PaperTheme.elevated)
                    .overlay(alignment: .bottom) { PaperTheme.hairline.frame(height: pixel) }
                }

                // Direct quick-add into this list
                HStack(spacing: 8) {
                    TextField("Add to \(destination.title)…", text: $newItemText)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(PaperTheme.editorField)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(PaperTheme.hairline, lineWidth: pixel))
                        .cornerRadius(4)
                        .submitLabel(.done)
                        .onSubmit { submitItem() }

                    PrecisionHardwareKey(title: "ADD", filled: false, compact: true) {
                        submitItem()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .overlay(alignment: .bottom) { PaperTheme.hairline.frame(height: pixel) }

                if destination.categoryFilter != "household",
                   let staples = api.status?.shoppingStaples, !staples.isEmpty {
                    ShoppingStaplesBar(staples: staples) { st in
                        Task {
                            await api.addShoppingItemRich(
                                listId: destination.listId,
                                name: st.name,
                                category: st.category ?? defaultCategory,
                                aisle: st.aisle ?? "",
                                quantity: st.quantity ?? "",
                                storeHint: st.storeHint ?? ""
                            )
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .overlay(alignment: .bottom) { PaperTheme.hairline.frame(height: pixel) }
                }

                if openItems.isEmpty && checkedItems.isEmpty {
                    Text("NO ITEMS YET")
                        .font(PrecisionType.monoSmall)
                        .foregroundColor(PaperTheme.muted)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 36)
                } else {
                    if !openItems.isEmpty {
                        if inStoreMode {
                            ForEach(aisleGroups.indices, id: \.self) { index in
                                let group = aisleGroups[index]
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(group.aisle.uppercased())
                                        .font(PrecisionType.eyebrow)
                                        .tracking(0.8)
                                        .foregroundColor(PaperTheme.muted)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 16)
                                        .padding(.top, 14)
                                        .padding(.bottom, 6)
                                        .overlay(alignment: .bottom) { PaperTheme.hairline.frame(height: pixel) }
                                    ForEach(group.items) { item in
                                        itemRow(item)
                                            .padding(.horizontal, 16)
                                            .background(PaperTheme.card)
                                            .overlay(alignment: .bottom) { PaperTheme.hairline.frame(height: pixel) }
                                    }
                                }
                            }
                        } else {
                            ForEach(openItems) { item in
                                itemRow(item)
                                    .padding(.horizontal, 16)
                                    .background(PaperTheme.card)
                                    .overlay(alignment: .bottom) { PaperTheme.hairline.frame(height: pixel) }
                            }
                        }
                    }

                    if !checkedItems.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack {
                                Text("CHECKED (\(checkedItems.count))")
                                    .font(PrecisionType.eyebrow)
                                    .tracking(0.8)
                                    .foregroundColor(PaperTheme.muted)
                                Spacer()
                                Button("CLEAR CHECKED") {
                                    Task { await api.clearCheckedShoppingItems(listId: destination.listId) }
                                }
                                .font(PrecisionType.eyebrow)
                                .foregroundColor(PaperTheme.crimson)
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 16)
                            .padding(.bottom, 8)
                            .overlay(alignment: .bottom) { PaperTheme.hairline.frame(height: pixel) }

                            ForEach(checkedItems) { item in
                                itemRow(item)
                                    .padding(.horizontal, 16)
                                    .background(PaperTheme.card)
                                    .overlay(alignment: .bottom) { PaperTheme.hairline.frame(height: pixel) }
                            }
                        }
                    }
                }
            }
            .padding(.bottom, inStoreMode ? 12 : 24)
        }
        .safeAreaInset(edge: .bottom) {
            if inStoreMode {
                VStack(spacing: 0) {
                    PaperTheme.hairline.frame(height: pixel)
                    Button {
                        if openItems.isEmpty {
                            inStoreMode = false
                            UIApplication.shared.isIdleTimerDisabled = false
                        } else {
                            showWrapUpSheet = true
                        }
                    } label: {
                        Text("DONE / WRAP UP")
                            .font(PrecisionType.monoReadout.weight(.bold))
                            .tracking(0.8)
                            .foregroundColor(PaperTheme.accentInk)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(PaperTheme.actionFill)
                            .cornerRadius(4)
                    }
                    .buttonStyle(GlassPressButtonStyle())
                    .accessibilityLabel("Done shopping and wrap up trip")
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(PaperTheme.canvas)
                }
            }
        }
        .destinationPaper(.shopping)
        .navigationTitle(destination.title)
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .task(id: inStoreMode) {
            guard inStoreMode else { return }
            while !Task.isCancelled && inStoreMode {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                guard !Task.isCancelled && inStoreMode else { break }
                if api.pendingSyncCount == 0 {
                    await api.refresh()
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    inStoreMode.toggle()
                    UIApplication.shared.isIdleTimerDisabled = inStoreMode
                } label: {
                    Image(systemName: inStoreMode ? "cart.fill" : "cart")
                        .foregroundColor(inStoreMode ? PaperTheme.accent : PaperTheme.ink)
                }
                Button {
                    askContext = AssistantContext(kind: "global", itemId: nil, label: destination.title)
                } label: {
                    Image(systemName: "wand.and.stars")
                        .foregroundColor(PaperTheme.accent)
                }
            }
        }
        .sheet(item: $editingItem) { item in
            ShoppingItemEditorSheet(api: api, item: item)
        }
        .sheet(item: $convertingItem) { item in
            ConvertShoppingItemSheet(api: api, item: item)
        }
        .sheet(item: $askContext) { ctx in
            AskChoreLockSheet(api: api, context: ctx)
        }
        .sheet(isPresented: $showWrapUpSheet) {
            wrapUpSheetContent(
                openItems: listItems.filter { !$0.checked },
                otherLists: (api.status?.shoppingLists ?? []).filter { $0.id != destination.listId }
            )
        }
        .alert(newListPromptCopyMode ? "Add to New List" : "Move to New List", isPresented: Binding(
            get: { newListPromptItem != nil },
            set: { if !$0 { newListPromptItem = nil; newListPromptName = "" } }
        )) {
            TextField("List name (e.g. Aldi, Kroger)", text: $newListPromptName)
            Button("Cancel", role: .cancel) { newListPromptItem = nil; newListPromptName = "" }
            Button(newListPromptCopyMode ? "Add" : "Move") {
                if let targetItem = newListPromptItem {
                    let lname = newListPromptName
                    let isCopy = newListPromptCopyMode
                    newListPromptItem = nil
                    newListPromptName = ""
                    Task {
                        if isCopy {
                            await api.copyShoppingItemToNewList(itemId: targetItem.id, newListName: lname)
                        } else {
                            await api.moveShoppingItemToNewList(itemId: targetItem.id, newListName: lname)
                        }
                    }
                }
            }
        }
    }

    private func submitItem() {
        let txt = newItemText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !txt.isEmpty else { return }
        newItemText = ""
        Task { await api.addShoppingItem(listId: destination.listId, name: txt, category: defaultCategory) }
    }

    private func groupedByAisle(_ items: [ShoppingItem]) -> [(aisle: String, items: [ShoppingItem])] {
        var groups: [String: [ShoppingItem]] = [:]
        for item in items {
            let raw = (item.aisle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let key = raw.isEmpty ? "Other" : raw
            groups[key, default: []].append(item)
        }
        return groups.keys.sorted { a, b in
            if a == "Other" { return false }
            if b == "Other" { return true }
            return a.localizedCaseInsensitiveCompare(b) == .orderedAscending
        }.map { (aisle: $0, items: groups[$0] ?? []) }
    }

    private func wrapUpSheetContent(openItems: [ShoppingItem], otherLists: [ShoppingList]) -> some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if openItems.isEmpty {
                        Text("All items checked off!")
                            .font(.subheadline)
                            .foregroundColor(PaperTheme.muted)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 20)
                    } else {
                        Text("\(openItems.count) item(s) still on \(destination.title)")
                            .font(.headline)
                            .foregroundColor(PaperTheme.ink)

                        VStack(spacing: 0) {
                            ForEach(Array(openItems.enumerated()), id: \.element.id) { idx, item in
                                HStack(spacing: 10) {
                                    Image(systemName: "circle")
                                        .foregroundColor(PaperTheme.muted)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundColor(PaperTheme.ink)
                                        if let aisle = item.aisle,
                                           !aisle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                            Text(aisle)
                                                .font(.caption2)
                                                .foregroundColor(PaperTheme.muted)
                                        }
                                    }
                                    Spacer()
                                    if !otherLists.isEmpty {
                                        Menu {
                                            ForEach(otherLists) { target in
                                                Button(target.name) {
                                                    Task { await api.moveShoppingItem(itemId: item.id, toListId: target.id) }
                                                }
                                            }
                                        } label: {
                                            Label("Move", systemImage: "folder")
                                                .font(.caption.weight(.semibold))
                                                .foregroundColor(PaperTheme.accent)
                                        }
                                        .accessibilityLabel("Move \(item.name)")
                                    }
                                }
                                .padding(.vertical, 10)
                                if idx < openItems.count - 1 { Divider() }
                            }
                        }
                        .padding(.horizontal, 14)
                        .liquidGlassCard(cornerRadius: 16)

                        if !otherLists.isEmpty {
                            Menu {
                                ForEach(otherLists) { target in
                                    Button {
                                        Task {
                                            for item in openItems {
                                                await api.moveShoppingItem(itemId: item.id, toListId: target.id)
                                            }
                                            showWrapUpSheet = false
                                            inStoreMode = false
                                            UIApplication.shared.isIdleTimerDisabled = false
                                        }
                                    } label: {
                                        Label(target.name, systemImage: "folder")
                                    }
                                }
                            } label: {
                                Label("Move all remaining to…", systemImage: "arrow.right.doc.on.clipboard")
                                    .font(.subheadline.weight(.bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(PaperTheme.elevated)
                                    .foregroundColor(PaperTheme.ink)
                                    .cornerRadius(12)
                            }
                        }
                    }

                    Button {
                        showWrapUpSheet = false
                        inStoreMode = false
                        UIApplication.shared.isIdleTimerDisabled = false
                    } label: {
                        Text("Keep on \(destination.title) & Exit")
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(PaperTheme.accentInk)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(PaperTheme.accentFill)
                            .cornerRadius(14)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Keep on \(destination.title) and exit in-store mode")
                }
                .padding()
            }
            .background(LiquidGlassBackdrop())
            .navigationTitle("Wrap Up")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }

    private func itemRow(_ item: ShoppingItem) -> some View {
        UnifiedShoppingItemRow(
            item: item,
            activeLists: api.status?.shoppingLists ?? [],
            showStoreBadge: destination.categoryFilter != nil,
            onToggle: { Task { await api.toggleShoppingItem(item.id) } },
            onEdit: { editingItem = item },
            onConvert: { convertingItem = item },
            onMoveToList: { destId in Task { await api.moveShoppingItem(itemId: item.id, toListId: destId) } },
            onMoveToNewList: {
                newListPromptCopyMode = false
                newListPromptName = ""
                newListPromptItem = item
            },
            onCopyToList: { destId, destName in
                Task { await api.copyShoppingItem(itemId: item.id, toListId: destId, listName: destName) }
            },
            onCopyToNewList: {
                newListPromptCopyMode = true
                newListPromptName = ""
                newListPromptItem = item
            },
            onAssign: { who in
                Task {
                    await api.updateShoppingItem(
                        item.id,
                        name: item.name,
                        quantity: item.quantity ?? "",
                        note: item.note ?? "",
                        storeHint: item.storeHint ?? "",
                        aisle: item.aisle ?? "",
                        category: item.category,
                        assignedTo: who,
                        listId: item.listId
                    )
                }
            },
            onDelete: { Task { await api.deleteShoppingItem(item.id) } },
            onAskChoreLock: {
                askContext = AssistantContext(kind: "shopping_item", itemId: item.id, label: item.name)
            },
            inStoreMode: inStoreMode
        )
    }
}

// CalendarCardView lives in CalendarViews.swift

// MARK: - Recipes (Gemini strips blog fluff -> Ingredients & Steps only)

struct RecipesView: View {
    @ObservedObject var api: APIClient
    @State private var urlInput = ""

    var body: some View {
        ZStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let err = api.errorMessage {
                        Text(err)
                            .font(.caption.bold())
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(PaperTheme.crimson)
                            .cornerRadius(10)
                    }

                    HStack(spacing: 8) {
                        TextField("Paste recipe URL", text: $urlInput)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(PaperTheme.card)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(PaperTheme.cardBorder))
                            .cornerRadius(12)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.go)
                            .onSubmit { submitRecipeURL() }

                        Button {
                            submitRecipeURL()
                        } label: {
                            if api.isLoading {
                                ProgressView().tint(PaperTheme.accentInk).frame(width: 68, height: 40)
                            } else {
                                Text("Import").font(.subheadline.weight(.bold)).frame(width: 68, height: 40)
                            }
                        }
                        .foregroundColor(PaperTheme.accentInk)
                        .background(PaperTheme.accentFill)
                        .cornerRadius(12)
                        .disabled(api.isLoading)
                    }

                    ForEach(api.status?.recipes ?? []) { recipe in
                        NavigationLink {
                            RecipeDetailView(api: api, recipe: recipe)
                        } label: {
                            HStack(spacing: 12) {
                                AppIconBadge(systemName: "fork.knife", tint: PaperTheme.accent, size: 38)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(recipe.title)
                                        .font(.headline)
                                        .foregroundColor(PaperTheme.ink)
                                        .lineLimit(2)
                                    Text("\(recipe.ingredients.count) ingredients · \(recipe.steps.count) steps" + (recipe.prepTime.isEmpty ? "" : " · \(recipe.prepTime)"))
                                        .font(.caption).foregroundColor(PaperTheme.muted)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(PaperTheme.muted)
                            }
                            .padding()
                            .background(PaperTheme.card)
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(PaperTheme.cardBorder))
                            .cornerRadius(14)
                        }
                        .contextMenu {
                            Button(role: .destructive) {
                                Task { await api.deleteRecipe(recipe.id) }
                            } label: { Label("Delete", systemImage: "trash") }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding()
            }
        }
        .destinationPaper(.recipes)
        .navigationTitle("Recipes")
    }

    private func submitRecipeURL() {
        var u = urlInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !u.isEmpty else { return }
        if !u.lowercased().hasPrefix("http://") && !u.lowercased().hasPrefix("https://") {
            u = "https://" + u
        }
        urlInput = ""
        Task { await api.importRecipe(url: u) }
    }
}

struct RecipeDetailView: View {
    @ObservedObject var api: APIClient
    let recipe: Recipe
    @State private var showSelectIngredients = false
    @State private var showEditRecipe = false

    private var liveRecipe: Recipe {
        api.status?.recipes?.first(where: { $0.id == recipe.id }) ?? recipe
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !liveRecipe.servings.isEmpty || !liveRecipe.prepTime.isEmpty {
                    Text([liveRecipe.servings, liveRecipe.prepTime].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline).foregroundColor(PaperTheme.muted)
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Ingredients").font(.headline).foregroundColor(PaperTheme.ink)
                        Spacer()
                        if !liveRecipe.ingredients.isEmpty {
                            Button("Pick for Groceries") {
                                showSelectIngredients = true
                            }
                            .font(.caption.bold())
                            .buttonStyle(.borderedProminent)
                            .tint(PaperTheme.sage)
                        }
                    }
                    ForEach(liveRecipe.ingredients, id: \.self) { ing in
                        Text("• \(ing)").foregroundColor(PaperTheme.ink)
                    }
                }
                .padding()
                .background(PaperTheme.card)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(PaperTheme.cardBorder))
                .cornerRadius(14)

                VStack(alignment: .leading, spacing: 10) {
                    Text("Steps").font(.headline).foregroundColor(PaperTheme.ink)
                    ForEach(Array(liveRecipe.steps.enumerated()), id: \.offset) { idx, step in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(idx + 1).").bold().foregroundColor(PaperTheme.terracotta)
                            Text(step).foregroundColor(PaperTheme.ink)
                        }
                    }
                }
                .padding()
                .background(PaperTheme.card)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(PaperTheme.cardBorder))
                .cornerRadius(14)
            }
            .padding()
        }
        .destinationPaper(.recipes)
        .navigationTitle(liveRecipe.title)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") { showEditRecipe = true }
            }
        }
        .sheet(isPresented: $showSelectIngredients) {
            SelectiveRecipeIngredientsSheet(api: api, recipe: liveRecipe)
        }
        .sheet(isPresented: $showEditRecipe) {
            RecipeEditorSheet(api: api, recipe: liveRecipe)
        }
    }
}

// MARK: - Cached Shareable Documents

struct DocumentsView: View {
    @ObservedObject var api: APIClient
    @State private var showPicker = false
    @State private var cachedURLs: [Int: URL] = [:]

    var body: some View {
        ZStack {
            ScrollView {
                VStack(spacing: 12) {
                    if let err = api.errorMessage {
                        Text(err)
                            .font(.caption.bold())
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(PaperTheme.crimson)
                            .cornerRadius(10)
                    }

                    let docs = api.status?.documents ?? []
                    if docs.isEmpty {
                        Text("Tap + to add a PDF or image from Files.")
                            .font(.subheadline)
                            .foregroundColor(PaperTheme.muted)
                            .padding(.top, 40)
                    } else {
                        ForEach(docs) { doc in
                            let localURL = cachedURLs[doc.id] ?? (api.isDocumentCached(doc) ? api.localDocumentURL(for: doc) : nil)
                            Group {
                                if let local = localURL {
                                    ShareLink(item: local) {
                                        documentCardContent(doc: doc, isCached: true)
                                    }
                                    .buttonStyle(.plain)
                                } else {
                                    Button {
                                        Task {
                                            if let u = await api.cacheDocument(doc) {
                                                cachedURLs[doc.id] = u
                                            }
                                        }
                                    } label: {
                                        documentCardContent(doc: doc, isCached: false)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .contextMenu {
                                Button(role: .destructive) {
                                    Task { await api.deleteDocument(doc) }
                                } label: { Label("Delete", systemImage: "trash") }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding()
            }
        }
        .destinationPaper(.documents)
        .navigationTitle("Documents")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showPicker = true } label: { Image(systemName: "plus") }
            }
        }
        .fileImporter(isPresented: $showPicker, allowedContentTypes: [.pdf, .image, .plainText, .data]) { result in
            switch result {
            case .success(let url):
                Task { await api.uploadDocument(fileURL: url, title: url.deletingPathExtension().lastPathComponent) }
            case .failure(let err):
                api.errorMessage = err.localizedDescription
            }
        }
    }
    private func documentCardContent(doc: SharedDocument, isCached: Bool) -> some View {
        HStack(spacing: 12) {
            AppIconBadge(
                systemName: doc.mimeType.contains("pdf") ? "doc.richtext.fill" : "photo.fill",
                tint: PaperTheme.amber,
                size: 40
            )
            VStack(alignment: .leading, spacing: 2) {
                Text(doc.title)
                    .font(.headline)
                    .foregroundColor(PaperTheme.ink)
                Text(isCached ? "Ready offline" : "Tap to download")
                    .font(.caption)
                    .foregroundColor(isCached ? PaperTheme.sage : PaperTheme.muted)
            }
            Spacer()
            Image(systemName: isCached ? "square.and.arrow.up" : "arrow.down.circle")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(isCached ? PaperTheme.accent : PaperTheme.muted)
        }
        .padding()
        .background(PaperTheme.card)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(PaperTheme.cardBorder))
        .cornerRadius(14)
    }
}

// MARK: - Spending & Income

struct FinancesView: View {
    @ObservedObject var api: APIClient
    @State private var showingAdd = false
    @State private var txType = "expense"
    @State private var amountStr = ""
    @State private var merchant = ""
    @State private var category = "Food"
    @State private var account = "DoorDash Card"

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let fin = api.status?.finances {
                    HStack(spacing: 10) {
                        summaryBox("Income", value: fin.monthIncome, color: PaperTheme.sage)
                        summaryBox("Spent", value: fin.monthExpense, color: PaperTheme.crimson)
                        summaryBox("Net", value: fin.monthNet, color: fin.monthNet >= 0 ? PaperTheme.sage : PaperTheme.crimson)
                    }

                    VStack(spacing: 0) {
                        ForEach(fin.transactions) { tx in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(tx.merchant).font(.headline).foregroundColor(PaperTheme.ink)
                                    Text("\(tx.account) · \(tx.category) · \(tx.txDate)")
                                        .font(.caption).foregroundColor(PaperTheme.muted)
                                }
                                Spacer()
                                Text("\(tx.txType == "income" ? "+" : "-")$\(String(format: "%.2f", tx.amount))")
                                    .font(.headline.monospacedDigit())
                                    .foregroundColor(tx.txType == "income" ? PaperTheme.sage : PaperTheme.crimson)
                            }
                            .padding(.vertical, 10)
                            .contextMenu {
                                Button(role: .destructive) {
                                    Task { await api.deleteTransaction(tx.id) }
                                } label: { Label("Delete", systemImage: "trash") }
                            }
                            Divider()
                        }
                    }
                    .padding()
                    .background(PaperTheme.card)
                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(PaperTheme.cardBorder))
                    .cornerRadius(16)
                }
            }
            .padding()
        }
        .destinationPaper(.spending)
        .navigationTitle("Spending & Income")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showingAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showingAdd) {
            NavigationStack {
                Form {
                    Picker("Type", selection: $txType) {
                        Text("Expense").tag("expense")
                        Text("Income").tag("income")
                    }.pickerStyle(.segmented)
                    TextField("Amount", text: $amountStr).keyboardType(.decimalPad)
                    TextField("Merchant / Source", text: $merchant)
                    TextField("Account (e.g. DoorDash Card, Checking)", text: $account)
                    TextField("Category", text: $category)
                }
                .navigationTitle("Add Entry")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showingAdd = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            if let amt = Double(amountStr), amt > 0 {
                                Task {
                                    await api.addTransaction(txType: txType, amount: amt, merchant: merchant, category: category, account: account)
                                    amountStr = ""; merchant = ""; showingAdd = false
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func summaryBox(_ label: String, value: Double, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(label).font(.caption).foregroundColor(PaperTheme.muted)
            Text("$\(String(format: "%.0f", value))").font(.headline.bold()).foregroundColor(color)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(PaperTheme.card)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(PaperTheme.cardBorder))
        .cornerRadius(14)
    }
}

// MARK: - Evening Journal

struct JournalView: View {
    @ObservedObject var api: APIClient
    var entryDate: String? = nil
    @State private var mood = 3
    @State private var text = ""
    @State private var loaded = false
    @State private var archiveQuery = ""
    @State private var activeOverrideDate: String? = nil

    private let moods = [(1, "😣"), (2, "😕"), (3, "😐"), (4, "🙂"), (5, "😄")]
    private var wordCount: Int { text.split { $0.isWhitespace }.count }

    private var effectiveDateLabel: String {
        if let ov = activeOverrideDate, !ov.isEmpty { return "Editing entry for \(ov)" }
        if let d = entryDate, !d.isEmpty { return "Entry for \(d)" }
        if let od = api.status?.journal.overdueDate, !od.isEmpty { return "Overdue entry for \(od)" }
        return "Evening Entry"
    }

    private var effectiveTargetDate: String? {
        if let ov = activeOverrideDate, !ov.isEmpty { return ov }
        if let d = entryDate, !d.isEmpty { return d }
        if let od = api.status?.journal.overdueDate, !od.isEmpty { return od }
        return nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    ForEach(moods, id: \.0) { m, emoji in
                        Button { mood = m } label: {
                            Text(emoji).font(.title2)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(mood == m ? PaperTheme.accent.opacity(0.22) : PaperTheme.card)
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(mood == m ? PaperTheme.accent : PaperTheme.cardBorder))
                                .cornerRadius(12)
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack {
                    Text(effectiveDateLabel).font(.headline).foregroundColor(PaperTheme.ink)
                    Spacer()
                    Text("\(wordCount) / 30 words\(wordCount >= 30 ? " ✓" : "")")
                        .font(.caption.bold())
                        .monospacedDigit()
                        .foregroundColor(wordCount >= 30 ? PaperTheme.sage : PaperTheme.accent)
                }

                TextEditor(text: $text)
                    .frame(minHeight: 180)
                    .padding(8)
                    .scrollContentBackground(.hidden)
                    .background(PaperTheme.editorField)
                    .foregroundColor(PaperTheme.ink)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(PaperTheme.cardBorder))
                    .cornerRadius(14)

                ProgressView(value: min(1.0, Double(wordCount) / 30.0))
                    .tint(wordCount >= 30 ? PaperTheme.sage : PaperTheme.accent)

                Button {
                    Task { await api.saveJournal(mood: mood, content: text, entryDate: effectiveTargetDate) }
                } label: {
                    Text(wordCount >= 30 ? "Save Entry" : "Save Draft")
                        .font(.headline)
                        .foregroundColor(PaperTheme.accentInk)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(wordCount >= 30 ? PaperTheme.completionFill : PaperTheme.accentFill)
                        .cornerRadius(12)
                }
                .buttonStyle(.plain)

                if let hist = api.status?.journal.history, !hist.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("RECENT ENTRIES")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(PaperTheme.muted)
                            Spacer()
                            if activeOverrideDate != nil {
                                Button("Back to Tonight") {
                                    activeOverrideDate = nil
                                    if let j = api.status?.journal.today {
                                        mood = j.mood > 0 ? j.mood : 3
                                        text = j.content
                                    }
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundColor(PaperTheme.accent)
                            }
                        }

                        TextField("Search journal archive…", text: $archiveQuery)
                            .font(.subheadline)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(PaperTheme.editorField)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(PaperTheme.cardBorder))
                            .cornerRadius(10)

                        let filtered = hist.filter {
                            archiveQuery.trimmingCharacters(in: .whitespaces).isEmpty
                                || ($0.content ?? "").localizedCaseInsensitiveContains(archiveQuery)
                                || $0.date.contains(archiveQuery)
                        }
                        ForEach(filtered.prefix(14)) { h in
                            Button {
                                activeOverrideDate = h.date
                                mood = max(1, min(5, h.mood))
                                text = h.content ?? ""
                            } label: {
                                HStack(alignment: .top, spacing: 10) {
                                    Text(moods.first { $0.0 == h.mood }?.1 ?? "😐")
                                        .font(.title3)
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack {
                                            Text(h.date)
                                                .font(.caption.weight(.bold))
                                                .foregroundColor(PaperTheme.ink)
                                            Spacer()
                                            Text("\(h.wordCount)w")
                                                .font(.caption2.monospacedDigit())
                                                .foregroundColor(h.wordCount >= 30 ? PaperTheme.sage : PaperTheme.muted)
                                        }
                                        if let body = h.content, !body.isEmpty {
                                            Text(body)
                                                .font(.caption)
                                                .foregroundColor(PaperTheme.muted)
                                                .lineLimit(2)
                                        }
                                    }
                                }
                                .padding(10)
                                .background(PaperTheme.card)
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(activeOverrideDate == h.date ? PaperTheme.accent : PaperTheme.cardBorder))
                                .cornerRadius(12)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.top, 8)
                }
            }
            .padding()
        }
        .destinationPaper(.journal)
        .navigationTitle("Journal")
        .onAppear {
            if !loaded, effectiveTargetDate == nil, let j = api.status?.journal.today {
                if j.mood > 0 { mood = j.mood }
                if !j.content.isEmpty { text = j.content }
                loaded = true
            }
        }
    }
}
