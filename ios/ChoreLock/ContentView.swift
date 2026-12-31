import SwiftUI
import PhotosUI

@ViewBuilder
private func todoVerbMenu(
    api: APIClient,
    id: Int,
    title: String,
    done: Bool,
    priority: String,
    notes: String,
    dueDate: String,
    dueTime: String,
    sharedWithLocalValue08X: Bool,
    fullItem: TodoItem,
    onAsk: @escaping () -> Void
) -> some View {
    if done {
        Button { Task { await api.toggleTodo(id) } } label: {
            Label("Undo", systemImage: "arrow.uturn.backward")
        }
        Divider()
        Button { Task { await api.duplicateTodo(id) } } label: {
            Label("Duplicate", systemImage: "plus.square.on.square")
        }
        Divider()
        Button(role: .destructive) {
            withAnimation(.easeOut(duration: 0.18)) { api.deleteTodoWithUndo(fullItem) }
        } label: {
            Label("Delete", systemImage: "trash")
        }
    } else {
        Menu {
            Button("Tonight") { Task { await api.snoozeTodo(id, preset: "tonight") } }
            Button("Tomorrow") { Task { await api.snoozeTodo(id, preset: "tomorrow") } }
            Button("This Weekend") { Task { await api.snoozeTodo(id, preset: "weekend") } }
            Button("Next Week") { Task { await api.snoozeTodo(id, preset: "next_week") } }
        } label: {
            Label("Schedule", systemImage: "calendar")
        }
        Menu {
            Button("Urgent") {
                Task { await api.updateTodoFull(id, title: title, notes: notes, dueDate: dueDate, dueTime: dueTime, priority: "urgent", sharedWithLocalValue08X: sharedWithLocalValue08X) }
            }
            Button("Important") {
                Task { await api.updateTodoFull(id, title: title, notes: notes, dueDate: dueDate, dueTime: dueTime, priority: "important", sharedWithLocalValue08X: sharedWithLocalValue08X) }
            }
            Button("Normal") {
                Task { await api.updateTodoFull(id, title: title, notes: notes, dueDate: dueDate, dueTime: dueTime, priority: "normal", sharedWithLocalValue08X: sharedWithLocalValue08X) }
            }
        } label: {
            Label(priority == "urgent" ? "Urgent" : (priority == "important" ? "Important" : "Normal"), systemImage: "flag.fill")
        }
        Menu {
            Button { Task { await api.moveTodoToChore(id, to: "daily") } } label: {
                Label("Daily Chore", systemImage: "sunrise.fill")
            }
            Button { Task { await api.moveTodoToChore(id, to: "weekly") } } label: {
                Label("Weekly Chore", systemImage: "calendar")
            }
            Button { Task { await api.moveTodoToChore(id, to: "as_needed") } } label: {
                Label("As Needed", systemImage: "tray")
            }
            Button { Task { await api.moveTodoToChore(id, to: "maintenance") } } label: {
                Label("Maintenance", systemImage: "wrench.and.screwdriver.fill")
            }
        } label: {
            Label("Make Chore", systemImage: "checkmark.circle")
        }
        Button { Task { _ = await api.planTask(["kind": "life", "id": id, "unsort": true]) } } label: {
            Label("Return to Sorting", systemImage: "tray.and.arrow.down")
        }
        Button { Task { await api.duplicateTodo(id) } } label: {
            Label("Duplicate", systemImage: "plus.square.on.square")
        }
        Divider()
        Button(role: .destructive) {
            withAnimation(.easeOut(duration: 0.18)) { api.deleteTodoWithUndo(fullItem) }
        } label: {
            Label("Delete", systemImage: "trash")
        }
        Divider()
        Button(action: onAsk) {
            Label("Ask ChoreLock…", systemImage: "wand.and.stars")
        }
    }
}

enum CameraDestination: Identifiable {
    case chore(Chore, isBefore: Bool, bypassTimer: Bool)
    case kitchen(kind: String, title: String, guidance: String, acceptedBadge: String?)

    var id: String {
        switch self {
        case .chore(let c, let isBefore, _): return "chore-\(c.id)-\(isBefore)"
        case .kitchen(let kind, _, _, _): return "kitchen-\(kind)"
        }
    }

    var title: String {
        switch self {
        case .chore(let c, let isBefore, _): return isBefore ? "Before · \(c.title)" : c.title
        case .kitchen(_, let title, _, _): return title
        }
    }

    var guidance: String {
        switch self {
        case .chore(let c, let isBefore, _):
            if isBefore { return "Show the starting state clearly before beginning." }
            return (c.cameraHint?.isEmpty == false ? c.cameraHint! : "Frame the finished chore clearly.")
        case .kitchen(_, _, let g, _): return g
        }
    }

    var acceptedBadge: String? {
        switch self {
        case .chore: return nil
        case .kitchen(_, _, _, let b): return b
        }
    }
}

enum AppTab: Int, Hashable {
    case dashboard = 0
    case chores = 1
    case life = 2
    case shared = 3
}

struct ContentView: View {
    @StateObject private var api = APIClient()
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var loudAlert = LoudAlertController()
    @ObservedObject private var geo = LocationGeofenceManager.shared
    @StateObject private var cal = CalendarManager()

    // Cold launch selects Dashboard (the first tab), left-to-right: Dashboard, Chores, Life, Shared
    @State private var selectedTab: AppTab = .dashboard
    @State private var shopFilter = "all"
    @State private var openShoppingFromStore = false
    @State private var deepLinkedShopDest: ShoppingDestination? = nil
    @State private var cameraDestination: CameraDestination?
    @State private var showSettings = false
    @State private var showSortingSheet = false
    @State private var showScoreDetail = false
    @State private var showJournalSheet = false
    @State private var journalTargetDate: String? = nil
    @State private var showTriage = false
    @State private var showArrivalKitchenCheck = false
    @State private var kitchenPhotos: [String: UIImage] = [:]
    @State private var arrivalPromptedOnce = false
    @State private var rescheduleTargetChore: Chore?
    @State private var detailTargetChoreId: Int?
    @State private var noteTargetChore: Chore?
    @State private var reminderTargetChore: Chore?
    @State private var showMaintenancePrompt = false
    @State private var showMaintenanceSheet = false
    @State private var triagePromptedOnce = false
    @State private var overdueUrgePromptedOnce = false
    @State private var lastLoudStageTriggered = false
    @State private var tardySnoozedUntil: [String: Date] = [:]
    @State private var tardyDismissCounts: [String: Int] = [:]
    @State private var showHistorySheet = false
    @State private var showOffDaySheet = false
    @State private var showFrictionSheet = false
    @State private var deepLinkedStoreName: String? = nil
    @State private var pendingFrictionGo = false
    @State private var pendingFrictionChoreId: Int? = nil
    @State private var highlightedChoreID: Int? = nil
    @State private var highlightedTodoID: Int? = nil
    @AppStorage("chorelock_last_notif_id") private var lastSeenNotifId: Int = 0
    @AppStorage("chorelock_last_maint_prompt_day") private var lastMaintPromptDay: String = ""
    @AppStorage("chorelock_appearance_mode") private var appearanceMode: String = "light"
    @AppStorage("chorelock_accent_theme") private var accentTheme: String = "forest"

    private func maybePromptSorting(from status: StatusResponse?) {
        // Sorting opens only from the persistent Unsorted (N) button; never auto-present on launch.
        _ = status
    }

    private var preferredScheme: ColorScheme? {
        switch appearanceMode {
        case "light": return .light
        case "system": return nil
        default: return .dark
        }
    }

    private var effectiveActiveStoreName: String? {
        deepLinkedStoreName ?? geo.activeStoreName
    }

    private func openVerification(for choreId: Int?) {
        let targetId = choreId ?? api.status?.chores.first(where: {
            $0.dueToday && !$0.completedToday && !$0.isMaintenance
        })?.id
        guard let id = targetId else {
            selectedTab = .chores
            return
        }
        if let chore = api.status?.chores.first(where: { $0.id == id }) {
            if chore.requirePhoto && !chore.completedToday {
                openChorePhoto(chore, isBefore: chore.requireBeforeAfter == true && chore.hasBeforePhoto != true)
                return
            }
        }
        detailTargetChoreId = id
    }

    private func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "chorelock" else { return }
        let host = (url.host ?? "").lowercased()
        switch host {
        case "verify":
            let pathParts = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
            let rawId = pathParts.last ?? ""
            if let choreId = Int(rawId) {
                if let chore = api.status?.chores.first(where: { $0.id == choreId }) {
                    if chore.requirePhoto && !chore.completedToday {
                        openChorePhoto(chore, isBefore: chore.requireBeforeAfter == true && chore.hasBeforePhoto != true)
                    } else {
                        detailTargetChoreId = choreId
                    }
                } else {
                    detailTargetChoreId = choreId
                }
            }
        case "store":
            let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let name = (queryItems.first(where: { $0.name.lowercased() == "name" })?.value ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return }
            deepLinkedStoreName = name
            selectedTab = .dashboard
            shopFilter = "all"
            openShoppingFromStore = true
            Task {
                await api.refresh()
                guard let status = api.status else { return }
                let match = StoreMatcher.match(storeName: name, in: status)
                LiveActivityManager.shared.startOrUpdateStoreActivity(
                    storeName: name,
                    items: match.openItems,
                    errands: match.openTodos
                )
            }
        case "journal":
            journalTargetDate = nil
            showJournalSheet = true
        case "kitchen":
            showArrivalKitchenCheck = true
        case "sweep":
            selectedTab = .dashboard
            Task { _ = await api.startSweep() }
        case "tab":
            let tabSlug = (url.pathComponents.filter { $0 != "/" && !$0.isEmpty }.last ?? "").lowercased()
            switch tabSlug {
            case "chores": selectedTab = .chores
            case "life": selectedTab = .life
            case "shared", "shop", "shopping": selectedTab = .shared
            case "dashboard", "home", "today": selectedTab = .dashboard
            default: break
            }
        case "list":
            let pathParts = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
            let listId = Int(pathParts.last ?? "")
            let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let catFilter = queryItems.first(where: { $0.name.lowercased() == "category" })?.value
            let openMatchedList: () -> Void = {
                guard let id = listId,
                      let lists = api.status?.shoppingLists,
                      let lst = lists.first(where: { $0.id == id }) else {
                    selectedTab = .shared
                    return
                }
                let isMain = !lst.isTemporary
                let title: String
                let icon: String
                let accent: String
                if isMain && catFilter == "food" {
                    title = "Grocery"; icon = "carrot.fill"; accent = "sage"
                } else if isMain && catFilter == "household" {
                    title = "Misc."; icon = "shippingbox.fill"; accent = "dustyBlue"
                } else {
                    title = lst.name; icon = "bag.fill"; accent = "terracotta"
                }
                let sub = (lst.canonicalStore ?? "").isEmpty ? nil : lst.canonicalStore
                deepLinkedShopDest = ShoppingDestination(
                    id: "deeplink-\(lst.id)-\(catFilter ?? "all")",
                    title: title,
                    subtitle: sub,
                    icon: icon,
                    accentHex: accent,
                    listId: lst.id,
                    categoryFilter: catFilter,
                    isDeletable: lst.isTemporary
                )
            }
            if api.status?.shoppingLists.contains(where: { $0.id == listId }) == true {
                openMatchedList()
            } else {
                Task {
                    await api.refresh()
                    openMatchedList()
                }
            }
        case "friction":
            showFrictionSheet = true
        default:
            break
        }
    }

    private var visibleTardyItems: [TardyItem] {
        guard let s = api.status, let items = s.tardyItems, !items.isEmpty else { return [] }
        let sweepRunning = (s.score?.sweepUntil ?? 0) > Int(Date().timeIntervalSince1970)
        if sweepRunning
            || cameraDestination != nil
            || showSortingSheet
            || showJournalSheet
            || showHistorySheet
            || showSettings
            || showScoreDetail
            || showArrivalKitchenCheck
            || showMaintenanceSheet
            || showTriage
            || showOffDaySheet
            || showFrictionSheet
            || detailTargetChoreId != nil
            || rescheduleTargetChore != nil
            || noteTargetChore != nil
            || reminderTargetChore != nil
        {
            return []
        }
        let now = Date()
        return items.filter { (tardySnoozedUntil[$0.uniqueKey] ?? .distantPast) <= now }
    }

    private func snoozeTardy(_ item: TardyItem) {
        let count = (tardyDismissCounts[item.uniqueKey] ?? 0) + 1
        tardyDismissCounts[item.uniqueKey] = count
        let mins: TimeInterval = count == 1 ? 20 : (count == 2 ? 35 : 60)
        tardySnoozedUntil[item.uniqueKey] = Date().addingTimeInterval(mins * 60)
    }

    private func snoozeTardyServer(_ item: TardyItem, preset: String) {
        let targetDate = NotificationManager.shared.snoozeDate(for: preset)
        tardySnoozedUntil[item.uniqueKey] = targetDate
        Task {
            await api.snoozeTardy(kind: item.kind, id: item.id, title: item.title, preset: preset)
        }
    }

    private func handleTardyAction(_ item: TardyItem) {
        if item.kind == "todo" {
            let onTodayChores = api.status?.weekProjections?
                .first(where: { $0.date == api.localToday })?.todos
                .contains(where: { $0.id == item.id }) == true
            if onTodayChores {
                highlightedChoreID = nil
                highlightedTodoID = item.id
                selectedTab = .chores
            } else {
                selectedTab = .life
            }
            return
        }
        if (item.planKind ?? "") == "journal" {
            journalTargetDate = api.status?.journal.overdueDate
            showJournalSheet = true
            return
        }
        highlightedTodoID = nil
        highlightedChoreID = item.id
        selectedTab = .chores
    }

    @State private var showGlobalAskSheet = false

    private let tabs: [(tab: AppTab, title: String, icon: String)] = [
        (.dashboard, "Dashboard", "house"), (.chores, "Chores", "checkmark.circle"),
        (.life, "Life", "list.bullet.circle"), (.shared, "Shared", "person.2")
    ]

    private var selectedTabLabel: String {
        tabs.first { $0.tab == selectedTab }?.title ?? "ChoreLock"
    }

    private func openKitchenCamera(kind: String) {
        let kc = api.status?.kitchenCheck
        let sinkOk = kc?.sinkOk == true
        let dwOk = kc?.dishwasherOk == true
        switch kind {
        case "sink":
            cameraDestination = .kitchen(
                kind: "sink",
                title: "Kitchen Sink",
                guidance: "Frame the sink basin clearly so ChoreLock can verify it's clear.",
                acceptedBadge: dwOk ? "Dishwasher verified" : nil
            )
        case "dishwasher":
            cameraDestination = .kitchen(
                kind: "dishwasher",
                title: "Dishwasher",
                guidance: "Show the running cycle light or open empty racks.",
                acceptedBadge: sinkOk ? "Sink verified" : nil
            )
        default:
            cameraDestination = .kitchen(
                kind: "wide",
                title: "Dishes & Sink",
                guidance: "Show both sink & dishwasher, or one clear view at a time.",
                acceptedBadge: sinkOk ? "Sink verified" : (dwOk ? "Dishwasher verified" : nil)
            )
        }
    }

    private func openChorePhoto(_ chore: Chore, isBefore: Bool) {
        let proof = api.choreProofStates[chore.id] ?? .idle
        if case .savedOnPhone = proof {
            Task { await api.retryPendingPhotos() }
            return
        }
        guard proof != .checking else { return }
        let low = chore.title.lowercased()
        if !isBefore && low.contains("dish") && !low.contains("filter") {
            let kc = api.status?.kitchenCheck
            if kc?.sinkOk == true && kc?.dishwasherOk != true {
                openKitchenCamera(kind: "dishwasher")
            } else if kc?.dishwasherOk == true && kc?.sinkOk != true {
                openKitchenCamera(kind: "sink")
            } else {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    showArrivalKitchenCheck = true
                }
            }
        } else {
            cameraDestination = .chore(chore, isBefore: isBefore, bypassTimer: false)
        }
    }

    @ViewBuilder
    private var activeTab: some View {
        switch selectedTab {
        case .dashboard:
            HomeLandingTab(
                api: api,
                cal: cal,
                shopFilter: $shopFilter,
                openShoppingTrigger: $openShoppingFromStore,
                activeStoreName: effectiveActiveStoreName,
                tardyItems: visibleTardyItems,
                onTardyAction: { handleTardyAction($0) },
                onTardySnooze: { item, preset in snoozeTardyServer(item, preset: preset) },
                onOpenHistory: { showHistorySheet = true },
                onOpenScoreDetail: { showScoreDetail = true },
                onOpenJournal: { targetDate in
                    journalTargetDate = targetDate
                    showJournalSheet = true
                },
                onOpenSorting: { showSortingSheet = true },
                onOpenChores: { selectedTab = .chores },
                onPhotoTap: openChorePhoto,
                onOpenSettings: { showSettings = true },
                onOpenOffDay: { showOffDaySheet = true }
            )
        case .chores:
            ChoresTab(
                api: api,
                highlightedChoreID: $highlightedChoreID,
                highlightedTodoID: $highlightedTodoID,
                onPhotoTap: openChorePhoto,
                onSubmitNow: { chore in
                    cameraDestination = .chore(chore, isBefore: false, bypassTimer: true)
                },
                onReschedule: { chore in
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        rescheduleTargetChore = chore
                    }
                },
                onAddNote: { chore in
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        noteTargetChore = chore
                    }
                },
                onAddReminder: { chore in
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        reminderTargetChore = chore
                    }
                },
                onOpenDetail: { chore in
                    detailTargetChoreId = chore.id
                },
                onReason: { chore in
                    Task { await api.openReasonChat(chore: chore) }
                },
                onOpenArrivalCheck: {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                        showArrivalKitchenCheck = true
                    }
                },
                onOpenSorting: { showSortingSheet = true },
                onOpenScoreDetail: { showScoreDetail = true },
                onOpenJournal: { targetDate in
                    journalTargetDate = targetDate
                    showJournalSheet = true
                },
                onOpenSettings: { showSettings = true }
            )
        case .life:
            TodoTab(api: api, onOpenSettings: { showSettings = true })
        case .shared:
            LocalValue08XTab(api: api, onOpenSettings: { showSettings = true })
        }
    }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                activeTab.frame(maxWidth: .infinity, maxHeight: .infinity)
                PrecisionBottomDock(tabs: tabs, selectedTab: $selectedTab, onAskTap: { showGlobalAskSheet = true })
            }
            .background(PaperTheme.canvas.ignoresSafeArea(edges: .bottom))
            .preferredColorScheme(preferredScheme)
            .tint(PaperTheme.accent)
            .sheet(isPresented: $showGlobalAskSheet) {
                AskChoreLockSheet(api: api, context: AssistantContext(kind: "global", itemId: nil, label: selectedTabLabel))
            }
            .sheet(isPresented: $showSettings) {
                SettingsSheet(api: api, geo: geo)
            }
            .sheet(isPresented: $showOffDaySheet) {
                OffDaySheet(api: api)
            }
            .sheet(isPresented: $showFrictionSheet, onDismiss: {
                if pendingFrictionGo {
                    pendingFrictionGo = false
                    let id = pendingFrictionChoreId
                    pendingFrictionChoreId = nil
                    openVerification(for: id)
                }
            }) {
                FrictionGateSheet(api: api, onGoDoChore: { id in
                    pendingFrictionGo = true
                    pendingFrictionChoreId = id
                })
            }
            .sheet(isPresented: $showSortingSheet) {
                SortingSheetView(api: api)
            }
            .sheet(isPresented: $showScoreDetail) {
                ScoreDetailSheet(
                    api: api,
                    onOpenJournal: { targetDate in
                        journalTargetDate = targetDate
                        showJournalSheet = true
                    },
                    onOpenSorting: {
                        showSortingSheet = true
                    }
                )
            }
            .sheet(isPresented: $showJournalSheet) {
                NavigationStack {
                    JournalView(api: api, entryDate: journalTargetDate)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { showJournalSheet = false }
                            }
                        }
                }
            }
            .sheet(isPresented: $showHistorySheet) {
                NavigationStack {
                    ActivityHistorySheet(events: api.status?.auditEvents ?? [])
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { showHistorySheet = false }
                            }
                        }
                }
            }
            .sheet(isPresented: $showMaintenanceSheet) {
                NavigationStack {
                    MaintenanceHubView(api: api)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { showMaintenanceSheet = false }
                            }
                        }
                }
            }
            .sheet(isPresented: Binding(
                get: { detailTargetChoreId != nil },
                set: { if !$0 { detailTargetChoreId = nil } }
            )) {
                if let cid = detailTargetChoreId {
                    ChoreDetailSheet(
                        api: api,
                        choreId: cid,
                        onPhotoTap: { chore, isBefore in
                            detailTargetChoreId = nil
                            cameraDestination = .chore(chore, isBefore: isBefore, bypassTimer: false)
                        },
                        onReschedule: { chore in
                            detailTargetChoreId = nil
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                rescheduleTargetChore = chore
                            }
                        },
                        onReason: { chore in
                            detailTargetChoreId = nil
                            Task { await api.openReasonChat(chore: chore) }
                        }
                    )
                }
            }

            if showTriage, let triageChores = api.status?.triage?.chores, !triageChores.isEmpty {
                TriagePopout(api: api, chores: triageChores) {
                    showTriage = false
                }
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
                .zIndex(50)
            }

            if let targetChore = rescheduleTargetChore {
                ReschedulePopout(api: api, chore: targetChore) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        rescheduleTargetChore = nil
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
                .zIndex(55)
            }

            if let noteChore = noteTargetChore {
                ChoreNotePopout(api: api, chore: noteChore) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        noteTargetChore = nil
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
                .zIndex(56)
            }

            if showArrivalKitchenCheck {
                ArrivalKitchenCheckPopout(
                    api: api, photos: $kitchenPhotos,
                    onSnap: { kind in
                        openKitchenCamera(kind: kind)
                    },
                    onDismiss: {
                        withAnimation(.easeOut(duration: 0.18)) {
                            kitchenPhotos.removeAll()
                            api.kitchenUploadError = nil
                            showArrivalKitchenCheck = false
                        }
                    }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
                .zIndex(57)
            }

            // Stage 3 LOUD ALERT overlay
            if loudAlert.isActive {
                (loudAlert.flashRed ? Color.red : Color.black)
                    .ignoresSafeArea()
                    .overlay(
                        VStack(spacing: 24) {
                            Text("GO DO YOUR SHIT!")
                                .font(.system(size: 42, weight: .black))
                                .foregroundColor(.white)
                                .multilineTextAlignment(.center)
                            Text(api.status?.inconsolableMessage ?? "Finish a chore before lockdown!")
                                .font(.headline)
                                .foregroundColor(.white.opacity(0.92))
                                .multilineTextAlignment(.center)
                                .padding(.horizontal)
                            HStack(spacing: 12) {
                                Button {
                                    loudAlert.stop()
                                    selectedTab = .chores
                                } label: {
                                    Text("Open Chores")
                                        .font(.headline.bold())
                                        .padding(.horizontal, 22)
                                        .padding(.vertical, 14)
                                        .background(Color.white)
                                        .foregroundColor(.red)
                                        .cornerRadius(14)
                                }
                                if api.status?.pacing.canSnooze == true {
                                    let slack = api.status?.pacing.slackMinutes ?? 15
                                    let snoozeMin = min(15, max(1, slack))
                                    Button {
                                        loudAlert.stop()
                                        Task { await api.snoozePacing(minutes: snoozeMin) }
                                    } label: {
                                        Text("Snooze \(snoozeMin)m")
                                            .font(.headline.bold())
                                            .padding(.horizontal, 20)
                                            .padding(.vertical, 14)
                                            .background(Color.black.opacity(0.6))
                                            .foregroundColor(.white)
                                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(PaperTheme.cardBorder, lineWidth: 1))
                                            .cornerRadius(14)
                                    }
                                }
                            }
                        }
                        .padding()
                    )
            }

            if let remChore = reminderTargetChore {
                ChoreReminderPopout(api: api, chore: remChore) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        reminderTargetChore = nil
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
                .zIndex(56)
            }

            if let notice = api.confirmation1Notice {
                Confirmation1Popout(notice: notice) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        api.confirmation1Notice = nil
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
                .zIndex(59)
            }

            if let undoMsg = api.undoBannerMessage {
                VStack {
                    Spacer()
                    HStack(spacing: 12) {
                        Text(undoMsg)
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(PaperTheme.ink)
                            .lineLimit(2)
                        Spacer()
                        Button("Undo") {
                            withAnimation(.easeOut(duration: 0.18)) {
                                api.performUndoDelete()
                            }
                        }
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(PaperTheme.accent)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .liquidGlassCard(cornerRadius: 14)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 64)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(70)
            }

            if showMaintenancePrompt {
                let unscheduled = (api.status?.chores ?? []).filter {
                    $0.isMaintenance && ($0.scheduledDate ?? "").isEmpty && ($0.lastCompletedDate ?? "").isEmpty
                }
                if !unscheduled.isEmpty {
                    MaintenancePromptPopout(
                        count: unscheduled.count,
                        onScheduleNow: {
                            lastMaintPromptDay = api.status?.today ?? ""
                            showMaintenancePrompt = false
                            showMaintenanceSheet = true
                        },
                        onLater: {
                            lastMaintPromptDay = api.status?.today ?? ""
                            showMaintenancePrompt = false
                        }
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.94)))
                    .zIndex(58)
                }
            }

            if let err = api.errorMessage, !err.isEmpty {
                InlineStatusBanner(message: err, isError: true) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        api.errorMessage = nil
                    }
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(61)
            } else if let celebration = api.passCelebration {
                InlineCompletionToast(
                    title: celebration.choreTitle,
                    message: celebration.message,
                    isUnlockEvent: celebration.isUnlockEvent
                ) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        api.passCelebration = nil
                    }
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(60)
            } else if let info = api.infoBanner, !info.isEmpty {
                InlineStatusBanner(message: info, isError: false) {
                    withAnimation(.easeOut(duration: 0.18)) {
                        api.infoBanner = nil
                    }
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(60)
            } else if api.isOffline || api.pendingSyncCount > 0 {
                let syncMsg = api.isOffline
                    ? (api.pendingSyncCount > 0 ? "Offline · \(api.pendingSyncCount) save(s) queued" : "Offline · Reconnecting…")
                    : "Syncing \(api.pendingSyncCount) pending save(s)…"
                InlineStatusBanner(message: syncMsg, isError: false) {}
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(59)
            }
        }
        .onChange(of: api.lastFailedPhotoEventId) { _, _ in
            loudAlert.triggerFailureBuzz()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                api.ensureCurrentLocalDay()
                Task {
                    await api.refresh()
                    maybePromptSorting(from: api.status)
                }
            } else {
                NotificationManager.shared.stopAudibleAlert()
            }
        }
        .fullScreenCover(item: $cameraDestination) { dest in
            GuidedCameraSheet(
                title: dest.title,
                guidance: dest.guidance,
                acceptedBadge: dest.acceptedBadge,
                acceptedThumbnail: {
                    if case .kitchen = dest, dest.acceptedBadge != nil {
                        return api.lastKitchenAcceptedImage
                    }
                    return nil
                }(),
                onImagePicked: { image in
                    let active = dest
                    cameraDestination = nil
                    switch active {
                    case .kitchen(let kind, _, _, _):
                        kitchenPhotos[kind] = image
                        showArrivalKitchenCheck = true
                    case .chore(let chore, let isBefore, let bypass):
                        Task {
                            if isBefore {
                                await api.uploadBeforePhoto(for: chore, image: image)
                            } else {
                                await api.verifyPhoto(for: chore, image: image, bypassTimer: bypass)
                            }
                        }
                    }
                },
                onCancel: {
                    cameraDestination = nil
                }
            )
            .ignoresSafeArea()
        }
        .sheet(item: $api.activeVerdictSession) { _ in
            PhotoVerdictSheet(api: api)
        }
        .sheet(item: $deepLinkedShopDest) { dest in
            NavigationStack {
                ShoppingListDetailView(api: api, destination: dest, activeStoreName: effectiveActiveStoreName)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Done") { deepLinkedShopDest = nil }
                                .fontWeight(.semibold)
                        }
                    }
            }
        }
        .onChange(of: geo.activeStoreFilter) { _, newFilter in
            if let f = newFilter {
                shopFilter = f
                selectedTab = .dashboard
                if let store = geo.activeStoreName, !store.isEmpty {
                    deepLinkedStoreName = store
                }
                openShoppingFromStore = true
            }
        }
        .onOpenURL { url in
            handleDeepLink(url)
        }
        .task {
            NotificationManager.shared.requestAuthorization()
            geo.onArrivedHome = { armed in
                Task {
                    await api.refresh()
                    if armed && api.status?.pacing.arrivalCheckNeeded == true {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                            showArrivalKitchenCheck = true
                        }
                    }
                }
            }
            geo.onLeftHome = {
                Task { await api.refresh() }
            }
            geo.onStoreArrival = { storeName in
                api.storeArrivalSummary(for: storeName)
            }
            await api.refresh()
            if let notifs = api.status?.recentNotifications, let maxId = notifs.map(\.id).max(), lastSeenNotifId == 0 {
                lastSeenNotifId = maxId
            }
            await cal.requestAccessAndLoad()
            if let st = api.status {
                geo.syncRegions(st.locations, locationReminders: st.locationReminders ?? [])
                NotificationManager.shared.syncAssistantReminders(st.reminders ?? [])
                maybePromptSorting(from: st)
            }

            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                await api.refresh()
                if let s = api.status {
                    geo.syncRegions(s.locations, locationReminders: s.locationReminders ?? [])
                    NotificationManager.shared.syncAssistantReminders(s.reminders ?? [])
                    if let notifs = s.recentNotifications {
                        let unseen = notifs.filter { $0.id > lastSeenNotifId }.sorted { $0.id < $1.id }
                        for n in unseen {
                            NotificationManager.shared.sendCalmReminder(title: n.title, body: n.body)
                            lastSeenNotifId = max(lastSeenNotifId, n.id)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Dashboard

struct HomeLandingTab: View {
    @ObservedObject var api: APIClient
    @ObservedObject var cal: CalendarManager
    @Binding var shopFilter: String
    @Binding var openShoppingTrigger: Bool
    let activeStoreName: String?
    let tardyItems: [TardyItem]
    let onTardyAction: (TardyItem) -> Void
    let onTardySnooze: (TardyItem, String) -> Void
    let onOpenHistory: () -> Void
    let onOpenScoreDetail: () -> Void
    let onOpenJournal: (String?) -> Void
    let onOpenSorting: () -> Void
    let onOpenChores: () -> Void
    let onPhotoTap: (Chore, Bool) -> Void
    let onOpenSettings: () -> Void
    let onOpenOffDay: () -> Void

    @State private var navigateToShopping = false

    var body: some View {
        NavigationStack {
            PrecisionDashboardView(api: api, cal: cal, shopFilter: $shopFilter,
                activeStoreName: activeStoreName, tardyItems: tardyItems,
                onTardyAction: onTardyAction, onTardySnooze: onTardySnooze,
                onOpenHistory: onOpenHistory, onOpenScoreDetail: onOpenScoreDetail,
                onOpenJournal: onOpenJournal, onOpenSorting: onOpenSorting,
                onOpenChores: onOpenChores, onPhotoTap: onPhotoTap, onOpenSettings: onOpenSettings,
                onOpenOffDay: onOpenOffDay)
                .navigationDestination(isPresented: $navigateToShopping) {
                    ShoppingView(api: api, shopFilter: $shopFilter, activeStoreName: activeStoreName)
                }
                .onChange(of: openShoppingTrigger, initial: true) { _, shouldOpen in
                    if shouldOpen {
                        navigateToShopping = true
                        openShoppingTrigger = false
                    }
                }
        }
    }
}

// MARK: - Chores

struct ChoresTab: View {
    @ObservedObject var api: APIClient
    @Binding var highlightedChoreID: Int?
    @Binding var highlightedTodoID: Int?
    let onPhotoTap: (Chore, Bool) -> Void
    let onSubmitNow: (Chore) -> Void
    let onReschedule: (Chore) -> Void
    let onAddNote: (Chore) -> Void
    let onAddReminder: (Chore) -> Void
    let onOpenDetail: (Chore) -> Void
    let onReason: (Chore) -> Void
    let onOpenArrivalCheck: () -> Void
    let onOpenSorting: () -> Void
    let onOpenScoreDetail: () -> Void
    let onOpenJournal: (String?) -> Void
    let onOpenSettings: () -> Void
    @State private var searchText = ""
    @State private var showAddTask = false
    @State private var selectedDay: Int = ChoresTab.todayWeekdayIndex()
    @State private var showCompletedRows = false
    @State private var sweepError: String? = nil
    @State private var timerItem: DayChoreItem?
    @State private var swipeOffset: CGFloat = 0
    @State private var swipeForward: Bool = true
    @State private var askContext: AssistantContext? = nil
    @State private var blinkOn = false
    @State private var highlightTask: Task<Void, Never>? = nil
    private static let dayFull = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    static func todayWeekdayIndex() -> Int {
        // Calendar weekday: 1=Sun, 2=Mon ... 7=Sat -> convert to 0=Mon ... 6=Sun
        let wd = Calendar.current.component(.weekday, from: Date())
        return (wd + 5) % 7
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            if let s = api.status {
                                totalsHeaderCard(s)
                                searchBar
                                weekdaySelectorBar
                                dayPlanSection(s)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .onAppear {
                        triggerHighlightIfNeeded(proxy: proxy)
                    }
                    .onChange(of: highlightedChoreID) { _, _ in
                        triggerHighlightIfNeeded(proxy: proxy)
                    }
                    .onChange(of: highlightedTodoID) { _, _ in
                        triggerHighlightIfNeeded(proxy: proxy)
                    }
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 24, coordinateSpace: .local)
                            .onChanged { value in
                                let dx = value.translation.width
                                let dy = value.translation.height
                                if abs(dx) > abs(dy) * 1.2 {
                                    swipeOffset = dx
                                }
                            }
                            .onEnded { value in
                                let dx = value.translation.width
                                let dy = value.translation.height
                                if abs(dx) > 55 && abs(dx) > abs(dy) * 1.2 {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    swipeForward = dx < 0
                                    withAnimation(.spring(response: 0.36, dampingFraction: 0.80)) {
                                        swipeOffset = 0
                                        if dx < 0 {
                                            selectedDay = (selectedDay + 1) % 7
                                        } else {
                                            selectedDay = (selectedDay + 6) % 7
                                        }
                                    }
                                } else {
                                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                                        swipeOffset = 0
                                    }
                                }
                            }
                    )
                }
                sweepDock
            }
            .pagePaper(.forest)
            .navigationTitle("Chores")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showAddTask) {
                UniversalAddTaskSheet(api: api, initialKind: .chore, initialDateISO: selectedDayISO,
                                      initialTitle: searchText) { searchText = "" }
            }
            .sheet(item: $timerItem) { item in
                TaskTimerSheet(title: item.full.title, choreID: item.id, occurrence: item.proj.dueDate, initialMinutes: item.full.durationMinutes ?? 5) {
                    Task { await api.completeChore(item.full, dueDate: item.proj.dueDate) }
                }
            }
            .sheet(item: $askContext) { ctx in
                AskChoreLockSheet(api: api, context: ctx)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text(DateLabelHelper.todayShort)
                        .font(PrecisionType.monoSmall)
                        .foregroundColor(PaperTheme.muted)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(action: onOpenSettings) { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
            }
            .onAppear {
                api.ensureCurrentLocalDay()
                selectedDay = ChoresTab.todayWeekdayIndex()
            }
            .onChange(of: api.localToday) { _, _ in
                selectedDay = ChoresTab.todayWeekdayIndex()
            }
            .refreshable { await api.refresh() }
        }
    }

    @ViewBuilder
    private var sweepDock: some View {
        if let until = api.status?.score?.sweepUntil, until > Int(Date().timeIntervalSince1970) {
            TimelineView(.periodic(from: .now, by: 1)) { tick in
                let remaining = until - Int(tick.date.timeIntervalSince1970)
                let minutes = api.status?.score?.sweepMinutes ?? 5
                if remaining > 0 {
                    // A sweep has a fixed server deadline. Replace the local timer's pause key with a clock.
                    PrecisionDockedTimerBar(title: "Clutter sweep", remainingSeconds: remaining,
                        totalSeconds: (minutes > 0 ? minutes : 5) * 60, isRunning: true, onTogglePause: {})
                        .allowsHitTesting(false)
                        .overlay(alignment: .topTrailing) {
                            Image(systemName: "timer")
                                .foregroundStyle(PaperTheme.muted)
                                .frame(width: 44, height: 44)
                                .background(PaperTheme.elevated)
                                .padding(.top, 8).padding(.trailing, 16)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Clutter sweep")
                        .accessibilityValue("\(remaining / 60) minutes, \(remaining % 60) seconds remaining")
                }
            }
        }
    }

    @ViewBuilder
    private func totalsHeaderCard(_ s: StatusResponse) -> some View {
        let sc = s.score
        let dailyPts = sc?.dailyPoints ?? 0
        let weeklyPts = sc?.weeklyPoints ?? 0
        let weeklyTarget = sc?.weeklyTarget ?? 850
        let weeklyPassed = sc?.weeklyPassed == true

        Button(action: onOpenScoreDetail) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Today")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.white.opacity(0.86))
                    Text("\(sc?.dailyScore100 ?? dailyPts)/100")
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundColor(.white)
                }
                Divider().frame(height: 24).background(PaperTheme.cardBorder)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Week")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.white.opacity(0.86))
                    Text("\(weeklyPts)/\(weeklyTarget)")
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundColor(weeklyPassed ? Color(red: 1, green: 0.86, blue: 0.53) : .white)
                }
                Spacer()
                HStack(spacing: 4) {
                    Image(systemName: s.isPhoneLocked ? "lock.fill" : "lock.open.fill")
                        .font(.caption2.weight(.bold))
                    Text(s.isPhoneLocked ? "Locked" : (s.isRequirementsMet ? "Unlocked" : "\(s.remainingUnlockItems.count) left"))
                        .font(.caption.weight(.semibold))
                }
                .foregroundColor(s.isPhoneLocked ? Color(red: 1, green: 0.82, blue: 0.52) : .white)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .precisionBand(PaperTheme.Stock.forest.tile)
        }
        .buttonStyle(.plain)
    }

    private var selectedDayISO: String {
        if let day = api.status?.weekProjections?.first(where: { $0.weekday == selectedDay }) {
            return day.date
        }
        let offset = (selectedDay - Self.todayWeekdayIndex() + 7) % 7
        return APIClient.localTodayString(Calendar.current.date(byAdding: .day, value: offset, to: Date()) ?? Date())
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(PaperTheme.muted)
            TextField("Filter chores…", text: $searchText)
                .font(.subheadline)
                .submitLabel(.search)
            if !searchText.isEmpty {
                Button { searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(PaperTheme.muted)
                }
                .accessibilityLabel("Clear search")
            }
            PrecisionHardwareKey(title: "+ ADD") { showAddTask = true }
        }
        .padding(.horizontal, 14)
        .precisionBand()
    }

    private var weekdaySelectorBar: some View {
        HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { index in
                let selected = selectedDay == index
                let today = index == ChoresTab.todayWeekdayIndex()
                Button {
                    swipeForward = index >= selectedDay
                    withAnimation(.easeOut(duration: 0.18)) { selectedDay = index }
                } label: {
                    Text(String(ChoresTab.dayFull[index].prefix(1)))
                        .font(PrecisionType.monoReadout.bold())
                        .foregroundStyle(selected ? PaperTheme.activeBlockInk : PaperTheme.ink)
                        .frame(width: 34, height: 34)
                        .background(selected ? PaperTheme.activeBlockBg : Color.clear)
                        .overlay(alignment: .bottom) {
                            if today && !selected { PrecisionLED(color: PaperTheme.muted, size: 4) }
                        }
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ChoresTab.dayFull[index] + (today ? ", today" : ""))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .precisionBand(PaperTheme.Stock.forest.paper)
    }

    private struct DayChoreItem: Identifiable {
        let proj: ProjectedChore
        let full: Chore
        var id: Int { proj.id }
    }

    private func buildDayItems(_ s: StatusResponse) -> (openChores: [DayChoreItem], doneChores: [DayChoreItem], openTodos: [ProjectedTodo]) {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let projection = s.weekProjections?.first(where: { $0.weekday == selectedDay })
        var choreById: [Int: Chore] = [:]
        for c in s.chores {
            if choreById[c.id] == nil { choreById[c.id] = c }
        }
        var openChores: [DayChoreItem] = []
        var doneChores: [DayChoreItem] = []
        for p in projection?.chores ?? [] {
            guard let full = choreById[p.id] else { continue }
            if !q.isEmpty && !full.title.lowercased().contains(q) { continue }
            let item = DayChoreItem(proj: p, full: full)
            if p.completedToday {
                doneChores.append(item)
            } else {
                openChores.append(item)
            }
        }
        let openTodos = (projection?.todos ?? []).filter { pt in
            !pt.done && (q.isEmpty || pt.title.lowercased().contains(q))
        }
        return (openChores, doneChores, openTodos)
    }

    @ViewBuilder
    private func dayPlanSection(_ s: StatusResponse) -> some View {
        let isTodaySel = selectedDay == ChoresTab.todayWeekdayIndex()
        let data = buildDayItems(s)
        let openChores = data.openChores
        let doneChores = data.doneChores
        let openTodos = data.openTodos

        if let swErr = sweepError, !swErr.isEmpty {
            Text(swErr)
                .font(.caption)
                .foregroundColor(PaperTheme.crimson)
        }

        let slots = ["AM", "Lunch", "PM"]
        let primaryID = slots.lazy.compactMap { slot in
            openChores.first { $0.proj.timeSlot == slot && $0.full.requirePhoto }?.id
        }.first
        VStack(spacing: 0) {
            ForEach(slots, id: \.self) { slot in
                daySlotGroup(
                    slot: slot,
                    slotChores: openChores.filter { $0.proj.timeSlot == slot },
                    slotTodos: openTodos.filter { $0.timeSlot == slot },
                    status: s, primaryID: primaryID,
                    isTodaySel: isTodaySel
                )
            }

            if !doneChores.isEmpty {
                completedDayGroup(doneChores: doneChores, isTodaySel: isTodaySel)
            }
        }
        .id(selectedDay)
        .offset(x: swipeOffset * 0.45)
        .opacity(max(0.65, 1.0 - abs(swipeOffset) / 420.0))
        .transition(
            .asymmetric(
                insertion: .move(edge: swipeForward ? .trailing : .leading).combined(with: .opacity),
                removal: .move(edge: swipeForward ? .leading : .trailing).combined(with: .opacity)
            )
        )
    }

    @ViewBuilder
    private func daySlotGroup(slot: String, slotChores: [DayChoreItem], slotTodos: [ProjectedTodo],
                              status s: StatusResponse, primaryID: Int?, isTodaySel: Bool) -> some View {
        if !slotChores.isEmpty || !slotTodos.isEmpty {
            PrecisionSectionHeading(title: TimeSlotStyle.from(slot).label, count: slotChores.count + slotTodos.count,
                                    stock: slot == "AM" ? .teal : (slot == "Lunch" ? .gold : .plum))
            ForEach(slotChores) { item in
                choreRow(item, today: isTodaySel, primary: isTodaySel && primaryID == item.id)
            }
            ForEach(slotTodos) { pt in
                let full = s.todos?.first { $0.id == pt.id }
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(pt.title).font(PrecisionType.rowTitle)
                        Text(pt.priority == "urgent" ? "LIFE · URGENT" : (pt.priority == "important" ? "LIFE · IMPORTANT" : "LIFE · NORMAL"))
                            .font(PrecisionType.monoSmall)
                            .foregroundStyle(pt.priority == "urgent" ? PaperTheme.crimson : (pt.priority == "important" ? PaperTheme.amber : PaperTheme.muted))
                    }
                    Spacer()
                    PrecisionCheckbox(checked: pt.done, accessibilityText: "Complete \(pt.title)") {
                        Task { await api.toggleTodo(pt.id) }
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 9)
                .precisionBand()
                .overlay(
                    Rectangle()
                        .fill(PaperTheme.crimson.opacity(highlightedTodoID == pt.id && blinkOn ? 0.18 : 0))
                        .overlay(
                            Rectangle()
                                .strokeBorder(PaperTheme.crimson.opacity(highlightedTodoID == pt.id && blinkOn ? 0.9 : 0), lineWidth: 2)
                        )
                        .allowsHitTesting(false)
                )
                .id("todo-\(pt.id)")
                .contextMenu { projectedTodoMenuItems(pt, full: full) }
            }
        }
    }

    private func completedDayGroup(doneChores: [DayChoreItem], isTodaySel: Bool) -> some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { showCompletedRows.toggle() }
            } label: {
                HStack {
                    Text("COMPLETED · \(doneChores.count)").font(PrecisionType.monoReadout)
                    Spacer()
                    Image(systemName: showCompletedRows ? "chevron.up" : "chevron.down").font(.caption)
                }
                .foregroundStyle(PaperTheme.sage)
                .padding(.horizontal, 16).frame(minHeight: 44)
                .precisionBand()
            }
            .buttonStyle(.plain)
            if showCompletedRows {
                ForEach(doneChores) { item in
                    choreRow(item, today: isTodaySel, primary: false)
                }
            }
        }
    }

    private func choreRow(_ item: DayChoreItem, today: Bool, primary: Bool) -> some View {
        let ch = item.full
        let p = item.proj
        let proof = api.choreProofStates[ch.id] ?? .idle
        let running = today && (api.status?.score?.sweepUntil ?? 0) > Int(Date().timeIntervalSince1970)
        let readout = PrecisionChoreReadout(ch, proof: proof, projection: p, today: today, running: running)
        let journal = p.planKind == "journal"
        let overdue = today && !(api.status?.journal.overdueDate ?? "").isEmpty
        let journalState = overdue ? "OVERDUE" : String(format: "%02d/04 THIS WEEK", api.status?.score?.journalThisWeek ?? 0)
        let showJournal = journal && !p.completedToday
        return VStack(spacing: 6) {
            HStack(spacing: 12) {
                Button {
                    if journal { openJournal() } else { onOpenDetail(ch) }
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(journal ? "Evening journal" : ch.title)
                            .font(PrecisionType.rowTitle)
                            .foregroundStyle(p.completedToday ? PaperTheme.muted : PaperTheme.ink)
                        HStack(spacing: 6) {
                            Text(showJournal ? journalState : readout.text)
                                .font(PrecisionType.monoSmall)
                                .foregroundStyle(showJournal ? (overdue ? PaperTheme.crimson : PaperTheme.muted) : readout.color)
                            if !p.completedToday && ch.dueWithin24h == true {
                                MetadataPill(text: "Due <24h", icon: "clock.fill", tint: PaperTheme.crimson)
                            }
                            if !p.completedToday && (ch.normalizedPriority == "important") {
                                MetadataPill(text: "Important", icon: "flag.fill", tint: PaperTheme.amber)
                            } else if !p.completedToday && ch.normalizedPriority == "urgent" && !ch.requirePhoto {
                                MetadataPill(text: "Urgent", icon: "flame.fill", tint: PaperTheme.crimson)
                            }
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                choreControl(item, primary: primary, proof: proof, running: running)
                    .disabled(!today && ch.category != "weekly" && ch.scheduleType != "weekly")
                PrecisionOverflowMenu(title: ch.title) {
                    choreRowMenuItems(item, today: today)
                }
            }
            if today && !p.completedToday && DailyAnchorArtKind.from(title: ch.title) == .dishes {
                kitchenStateStrip
            }
            if today && !p.completedToday && ch.requireBeforeAfter == true && ch.hasBeforePhoto == true {
                beforePhotoStrip(chore: ch)
            }
            if today && !p.completedToday, let inlineVerdict = inlineVerdict(for: ch, proof: proof) {
                inlineVerdictStrip(chore: ch, dueDate: p.dueDate, verdict: inlineVerdict)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .precisionBand()
        .overlay(
            Rectangle()
                .fill(PaperTheme.crimson.opacity(highlightedChoreID == ch.id && blinkOn ? 0.18 : 0))
                .overlay(
                    Rectangle()
                        .strokeBorder(PaperTheme.crimson.opacity(highlightedChoreID == ch.id && blinkOn ? 0.9 : 0), lineWidth: 2)
                )
                .allowsHitTesting(false)
        )
        .id("chore-\(ch.id)")
        .contextMenu {
            choreRowMenuItems(item, today: today)
        }
    }

    private func triggerHighlightIfNeeded(proxy: ScrollViewProxy) {
        let targetID: String
        if let cid = highlightedChoreID {
            targetID = "chore-\(cid)"
        } else if let tid = highlightedTodoID {
            targetID = "todo-\(tid)"
        } else {
            return
        }
        searchText = ""
        selectedDay = ChoresTab.todayWeekdayIndex()
        highlightTask?.cancel()
        highlightTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 120_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.25)) {
                proxy.scrollTo(targetID, anchor: .center)
            }
            for _ in 0..<3 {
                withAnimation(.easeInOut(duration: 0.22)) { blinkOn = true }
                try? await Task.sleep(nanoseconds: 260_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.22)) { blinkOn = false }
                try? await Task.sleep(nanoseconds: 220_000_000)
                guard !Task.isCancelled else { return }
            }
            highlightedChoreID = nil
            highlightedTodoID = nil
        }
    }

    @ViewBuilder
    private func choreRowMenuItems(_ item: DayChoreItem, today: Bool) -> some View {
        let ch = item.full
        let p = item.proj
        if ch.requirePhoto {
            Button {
                Task { await api.openReasonChat(chore: ch, dueDate: p.dueDate) }
            } label: {
                Label("Reason w/ Agent", systemImage: "bubble.left.and.text.bubble.right")
            }
        }
        if !p.completedToday && ch.requireBeforeAfter == true && ch.hasBeforePhoto == true {
            Button { onSubmitNow(ch) } label: {
                Label("Submit Early", systemImage: "camera.badge.clock")
            }
        }
        if DailyAnchorArtKind.from(title: ch.title) == .dishes {
            Button { onOpenArrivalCheck() } label: {
                Label("Kitchen State", systemImage: "dishwasher")
            }
        }
        Button { onOpenDetail(ch) } label: {
            Label("Details", systemImage: "info.circle")
        }
        Divider()
        choreActionMenuItems(for: ch, occurrenceDueDate: p.dueDate)
    }

    private var kitchenStateStrip: some View {
        let kitchen = api.status?.kitchenCheck
        let sink = kitchen.map { kitchenShortState($0.sinkState) } ?? ""
        let dishwasher = kitchen.map { kitchenShortState($0.dishwasherState) } ?? ""
        let detail = sink.isEmpty || dishwasher.isEmpty
            ? "SET SINK & DISHWASHER STATE"
            : "SINK: \(sink) · DW: \(dishwasher)"
        return Button(action: onOpenArrivalCheck) {
            HStack(spacing: 7) {
                Image(systemName: "dishwasher")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PaperTheme.muted)
                Text(detail)
                    .font(PrecisionType.monoSmall)
                    .foregroundStyle(PaperTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(PaperTheme.muted)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PaperTheme.card)
            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(PaperTheme.hairline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func kitchenShortState(_ state: String) -> String {
        switch state {
        case "empty": return "CLEAN"
        case "has_dishes": return "DIRTY"
        case "rinsed_waiting": return "RINSED"
        case "running": return "RUNNING"
        case "needs_unloading": return "UNLOAD DW"
        case "needs_loading": return "LOAD DW"
        default: return ""
        }
    }

    private func inlineVerdict(for chore: Chore, proof: ChoreProofState) -> (message: String, color: Color)? {
        switch proof {
        case .oneThingLeft(let message): return (message, PaperTheme.signalOrange)
        case .needsAnotherAngle(let message): return (message, PaperTheme.amber)
        default:
            if chore.lastAttempt?.passed == 0, let message = chore.lastAttempt?.reason {
                return (message, PaperTheme.signalOrange)
            }
            return nil
        }
    }

    private func beforePhotoStrip(chore: Chore) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let minGap = chore.minPhotoGapSeconds ?? 60
            let taken = beforePhotoDate(chore.beforeTakenAt)
            let elapsed = taken.map { Int(context.date.timeIntervalSince($0)) } ?? minGap
            let remaining = max(0, minGap - elapsed)
            HStack(spacing: 8) {
                Circle()
                    .fill(PaperTheme.sage)
                    .frame(width: 6, height: 6)
                Text(remaining > 0 ? "BEFORE SAVED · \(remaining / 60):\(String(format: "%02d", remaining % 60))" : "BEFORE SAVED")
                    .font(PrecisionType.monoSmall)
                    .foregroundStyle(PaperTheme.muted)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button("Submit Early") { onSubmitNow(chore) }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PaperTheme.signalOrange)
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PaperTheme.card)
            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(PaperTheme.hairline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        }
    }

    private func beforePhotoDate(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return formatter.date(from: String(value.prefix(19)))
    }

    private func inlineVerdictStrip(chore: Chore, dueDate: String?, verdict: (message: String, color: Color)) -> some View {
        HStack(alignment: .center, spacing: 8) {
            Circle()
                .fill(verdict.color)
                .frame(width: 7, height: 7)
            Text(verdict.message)
                .font(.caption)
                .foregroundStyle(PaperTheme.ink)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                Task { await api.openReasonChat(chore: chore, dueDate: dueDate) }
            } label: {
                Text("Reason w/ Agent")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(PaperTheme.accentInk)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(PaperTheme.actionFill)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(PaperTheme.card)
        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(PaperTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }

    private func openJournal() {
        let date = api.status?.journal.overdueDate ?? ""
        onOpenJournal(date.isEmpty ? nil : date)
    }

    @ViewBuilder
    private func choreControl(_ item: DayChoreItem, primary: Bool, proof: ChoreProofState, running: Bool) -> some View {
        let ch = item.full
        let p = item.proj
        if p.planKind == "journal" {
            PrecisionShutterButton(style: .outlineCheck, accessibilityText: "Open journal", action: openJournal)
        } else if p.planKind == "sweep" {
            PrecisionShutterButton(style: p.completedToday ? .outlineCheck : .outlinePlay, accessibilityText: "Start clutter sweep") {
                Task { sweepError = await api.startSweep() }
            }
            .disabled(running || p.completedToday)
        } else if p.completedToday {
            PrecisionHardwareSwitch(isOn: true, accessibilityText: "Undo \(ch.title)") {
                Task { await api.uncompleteChore(ch, dueDate: p.dueDate) }
            }
        } else if ch.requirePhoto {
            PrecisionShutterButton(style: primary ? .primaryOrange : .outlineCamera, accessibilityText: "Verify \(ch.title)") {
                onPhotoTap(ch, ch.requireBeforeAfter == true && ch.hasBeforePhoto != true)
            }
            .disabled(proof == .checking)
        } else if (ch.durationMinutes ?? 0) > 0 {
            PrecisionShutterButton(style: .outlinePlay, accessibilityText: "Start timer for \(ch.title)") {
                timerItem = item
            }
        } else {
            PrecisionHardwareSwitch(isOn: false, accessibilityText: "Complete \(ch.title)") {
                Task { await api.completeChore(ch, dueDate: p.dueDate) }
            }
        }
    }

    @ViewBuilder
    private func projectedTodoMenuItems(_ pt: ProjectedTodo, full: TodoItem?) -> some View {
        let fullItem = full ?? TodoItem(
            id: pt.id,
            title: pt.title,
            notes: pt.notes,
            dueDate: pt.dueDate,
            tier: nil,
            dateMode: nil,
            dueTime: pt.dueTime,
            priority: pt.priority,
            dueAt: nil,
            storeTag: nil,
            sharedWithLocalValue08X: pt.sharedWithLocalValue08X,
            done: pt.done
        )
        todoVerbMenu(
            api: api,
            id: pt.id,
            title: pt.title,
            done: pt.done,
            priority: pt.priority,
            notes: full?.notes ?? pt.notes,
            dueDate: pt.dueDate,
            dueTime: full?.dueTime ?? pt.dueTime,
            sharedWithLocalValue08X: full?.sharedWithLocalValue08X ?? pt.sharedWithLocalValue08X,
            fullItem: fullItem,
            onAsk: { askContext = AssistantContext(kind: "life", itemId: pt.id, label: pt.title) }
        )
    }

    @ViewBuilder
    private func choreActionMenuItems(for chore: Chore, occurrenceDueDate: String? = nil) -> some View {
        let isAnchor = DailyAnchorArtKind.from(title: chore.title) != nil
        let isRitual = (chore.planKind == "sweep" || chore.planKind == "journal")
        let isOrdinaryDaily = !isAnchor && !isRitual && !chore.isMaintenance && (chore.scheduleType == "daily" || chore.category == "daily")

        if chore.completedToday {
            // Completed chores: recovery & verification history only
            if chore.requirePhoto && chore.lastAttempt != nil {
                Button { onReason(chore) } label: {
                    Label("Verification History", systemImage: "checkmark.seal")
                }
            }
            if !isRitual {
                Button {
                    Task { await api.uncompleteChore(chore, dueDate: occurrenceDueDate) }
                } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                }
            }
        } else if isRitual {
            // Tier B: Built-in Daily Rituals (Sweep, Journal)
            Button { onAddReminder(chore) } label: {
                Label("Remind Me…", systemImage: "bell.fill")
            }
            Divider()
            Button {
                askContext = AssistantContext(kind: "chore", itemId: chore.id, label: chore.title)
            } label: {
                Label("Ask ChoreLock…", systemImage: "wand.and.stars")
            }
        } else if isAnchor {
            // Tier A: Core Daily Anchors (Make the Bed, Dishes & Sink, Litter Box)
            Button { onAddNote(chore) } label: {
                Label((chore.note ?? "").isEmpty ? "Add Note…" : "Edit Note…", systemImage: "note.text")
            }
            Button { onAddReminder(chore) } label: {
                Label("Remind Me…", systemImage: "bell.fill")
            }
            Divider()
            Button {
                askContext = AssistantContext(kind: "chore", itemId: chore.id, label: chore.title)
            } label: {
                Label("Ask ChoreLock…", systemImage: "wand.and.stars")
            }
        } else if isOrdinaryDaily {
            // Tier C: User-created ordinary daily chores
            Button { onAddNote(chore) } label: {
                Label((chore.note ?? "").isEmpty ? "Add Note…" : "Edit Note…", systemImage: "note.text")
            }
            Button { onAddReminder(chore) } label: {
                Label("Remind Me…", systemImage: "bell.fill")
            }
            Divider()
            Button(role: .destructive) {
                withAnimation(.easeOut(duration: 0.18)) { api.deleteChoreWithUndo(chore) }
            } label: {
                Label("Delete", systemImage: "trash")
            }
            Divider()
            Button {
                askContext = AssistantContext(kind: "chore", itemId: chore.id, label: chore.title)
            } label: {
                Label("Ask ChoreLock…", systemImage: "wand.and.stars")
            }
        } else if chore.isMaintenance {
            // Tier E: Maintenance chores
            Button { onAddNote(chore) } label: {
                Label((chore.note ?? "").isEmpty ? "Add Note…" : "Edit Note…", systemImage: "note.text")
            }
            Button { onReschedule(chore) } label: {
                Label("Change Date…", systemImage: "calendar.badge.clock")
            }
            Button { onAddReminder(chore) } label: {
                Label("Remind Me…", systemImage: "bell.fill")
            }
            Button { Task { await api.flagChore(chore.id) } } label: {
                Label(chore.isUrgent == true ? "Clear Urgent" : "Urgent", systemImage: "flame.fill")
            }
            Divider()
            Button {
                askContext = AssistantContext(kind: "chore", itemId: chore.id, label: chore.title)
            } label: {
                Label("Ask ChoreLock…", systemImage: "wand.and.stars")
            }
        } else {
            // Tier D: Weekly / One-Time / Errand Chores
            Button { onAddNote(chore) } label: {
                Label((chore.note ?? "").isEmpty ? "Add Note…" : "Edit Note…", systemImage: "note.text")
            }
            Menu {
                Button { Task { await api.quickRescheduleChore(chore, daysFromNow: 0) } } label: {
                    Label("Today", systemImage: "sun.max.fill")
                }
                Button { Task { await api.quickRescheduleChore(chore, daysFromNow: 1) } } label: {
                    Label("Tomorrow", systemImage: "sunrise.fill")
                }
                Button {
                    let offset = UniversalAddTaskSheet.weekendOffset(from: Date())
                    Task { await api.quickRescheduleChore(chore, daysFromNow: offset) }
                } label: {
                    Label("This Weekend", systemImage: "calendar")
                }
                Button { Task { await api.quickRescheduleChore(chore, daysFromNow: 7) } } label: {
                    Label("Next Week", systemImage: "calendar.badge.plus")
                }
                Divider()
                Button { onReschedule(chore) } label: {
                    Label("Pick Date…", systemImage: "calendar.badge.clock")
                }
            } label: {
                Label("Schedule", systemImage: "calendar")
            }
            Button { onAddReminder(chore) } label: {
                Label("Remind Me…", systemImage: "bell.fill")
            }
            Button { Task { await api.flagChore(chore.id) } } label: {
                Label(chore.isUrgent == true ? "Clear Urgent" : "Urgent", systemImage: "flame.fill")
            }
            Menu {
                if chore.category != "daily" && chore.scheduleType != "daily" {
                    Button { Task { await api.moveChore(chore.id, to: "daily") } } label: {
                        Label("Daily", systemImage: "sunrise.fill")
                    }
                }
                if chore.scheduleType != "weekly" {
                    Button { Task { await api.moveChore(chore.id, to: "weekly") } } label: {
                        Label("Weekly", systemImage: "calendar")
                    }
                }
                if chore.section != "as_needed" {
                    Button { Task { await api.moveChore(chore.id, to: "as_needed") } } label: {
                        Label("As Needed", systemImage: "tray")
                    }
                }
                Button { Task { await api.moveChore(chore.id, to: "maintenance") } } label: {
                    Label("Maintenance", systemImage: "wrench.and.screwdriver.fill")
                }
                if (chore.planKind ?? "").isEmpty {
                    Divider()
                    Button { Task { await api.moveChoreToLife(chore.id) } } label: {
                        Label("Move to Life", systemImage: "list.bullet.circle")
                    }
                    Button {
                        Task { _ = await api.planTask(["kind": "chore", "id": chore.id, "unsort": true]) }
                    } label: {
                        Label("Return to Sorting", systemImage: "tray.and.arrow.down")
                    }
                }
            } label: {
                Label("Move", systemImage: "folder")
            }
            Button { Task { await api.duplicateChore(chore.id) } } label: {
                Label("Duplicate", systemImage: "plus.square.on.square")
            }
            Divider()
            Button(role: .destructive) {
                withAnimation(.easeOut(duration: 0.18)) {
                    api.deleteChoreWithUndo(chore)
                }
            } label: {
                Label("Delete", systemImage: "trash")
            }
            Divider()
            Button {
                askContext = AssistantContext(kind: "chore", itemId: chore.id, label: chore.title)
            } label: {
                Label("Ask ChoreLock…", systemImage: "wand.and.stars")
            }
        }
    }

}

struct PhotoVerdictSheet: View {
    @ObservedObject var api: APIClient
    @State private var replyText = ""
    @State private var pendingAttachments: [ChatPhotoAttachment] = []
    @State private var selectedPickerItems: [PhotosPickerItem] = []
    @State private var showFollowupCamera = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let session = api.activeVerdictSession {
                    let badge = verdictBadge(for: session)
                    // Header with photo & pass/fail pill
                    HStack(spacing: 12) {
                        if let img = session.photo {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 64, height: 64)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(PaperTheme.hairline, lineWidth: 1))
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(session.choreTitle)
                                .font(.headline)
                                .foregroundColor(PaperTheme.ink)
                            Text(badge.title)
                                .font(PrecisionType.monoSmall.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(badge.color.opacity(0.16))
                                .foregroundColor(badge.color)
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(PaperTheme.hairline, lineWidth: 1))
                            if session.passed, let s = api.status {
                                let due = s.chores.filter { $0.dueToday && !$0.isMaintenance }
                                let done = due.filter(\.completedToday).count
                                Text("Nice work! \(done) of \(due.count) done today.")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(PaperTheme.sage)
                            }
                        }
                        Spacer()
                    }
                    .padding()
                    .background(PaperTheme.card)
                    .overlay(Divider(), alignment: .bottom)

                    // Chat thread
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 10) {
                                ForEach(session.messages) { msg in
                                    verdictBubble(msg)
                                        .id(msg.id)
                                }
                                if api.isSendingVerdictReply {
                                    HStack(spacing: 8) {
                                        ProgressView().scaleEffect(0.85)
                                        Text("Gemini is thinking...")
                                            .font(.caption)
                                            .foregroundColor(PaperTheme.muted)
                                    }
                                    .padding(.top, 4)
                                }
                            }
                            .padding()
                        }
                        .onChange(of: session.messages.count) { _, _ in
                            if let lastId = session.messages.last?.id {
                                withAnimation { proxy.scrollTo(lastId, anchor: .bottom) }
                            }
                        }
                    }

                    // Reply composer
                    verdictComposer
                }
            }
            .background(PaperTheme.canvas.ignoresSafeArea())
            .navigationTitle("Reason w/ Agent")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { api.activeVerdictSession = nil }
                }
            }
            .fullScreenCover(isPresented: $showFollowupCamera) {
                CameraPicker(
                    sourceType: .camera,
                    onImagePicked: { _ in },
                    onCaptured: { attachment in
                        if pendingAttachments.count < 6 {
                            pendingAttachments.append(attachment)
                        }
                    }
                )
                .ignoresSafeArea()
            }
            .onChange(of: selectedPickerItems) { _, items in
                guard !items.isEmpty else { return }
                let picked = items
                selectedPickerItems = []
                Task {
                    for item in picked {
                        guard pendingAttachments.count < 6 else { break }
                        if let data = try? await item.loadTransferable(type: Data.self),
                           let img = UIImage(data: data) {
                            let captured = extractEXIFCaptureDate(from: data)
                            pendingAttachments.append(
                                ChatPhotoAttachment(image: img, capturedAt: captured, source: "library")
                            )
                        }
                    }
                }
            }
        }
    }

    private func verdictBadge(for session: PhotoVerdictSession) -> (title: String, color: Color) {
        if session.passed { return ("VERIFIED", PaperTheme.sage) }
        if session.advisory || session.verdictStatus == "advisory" { return ("AGENT CHAT", PaperTheme.muted) }
        if session.verdictStatus == "unclear" { return ("NEED ANOTHER ANGLE", PaperTheme.amber) }
        return ("ONE THING LEFT", PaperTheme.signalOrange)
    }

    @ViewBuilder
    private func verdictBubble(_ msg: VerdictChatTurn) -> some View {
        let isUser = msg.role == "user"
        let bubblePhotos: [UIImage] = !msg.photos.isEmpty ? msg.photos : (msg.photo.map { [$0] } ?? [])
        HStack {
            if isUser { Spacer(minLength: 40) }
            VStack(alignment: .leading, spacing: 7) {
                if bubblePhotos.count == 1, let img = bubblePhotos.first {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 180, maxHeight: 130)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(PaperTheme.hairline, lineWidth: 1))
                } else if bubblePhotos.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(bubblePhotos.enumerated()), id: \.offset) { _, img in
                                Image(uiImage: img)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 84, height: 84)
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(PaperTheme.hairline, lineWidth: 1))
                            }
                        }
                    }
                }
                Text(msg.text)
                    .font(.subheadline)
                    .foregroundStyle(isUser ? PaperTheme.accentInk : PaperTheme.ink)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(isUser ? PaperTheme.signalOrange : PaperTheme.card)
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(isUser ? Color.clear : PaperTheme.hairline, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            if !isUser { Spacer(minLength: 40) }
        }
    }

    private var verdictComposer: some View {
        let canSend = (!replyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !pendingAttachments.isEmpty) && !api.isSendingVerdictReply
        let remainingSlots = max(1, 6 - pendingAttachments.count)
        return VStack(alignment: .leading, spacing: 8) {
            if !pendingAttachments.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(pendingAttachments) { att in
                            VStack(spacing: 3) {
                                ZStack(alignment: .topTrailing) {
                                    Image(uiImage: att.image)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 56, height: 56)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(PaperTheme.hairline, lineWidth: 1))
                                    Button {
                                        pendingAttachments.removeAll { $0.id == att.id }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 16))
                                            .foregroundStyle(PaperTheme.ink, PaperTheme.canvas)
                                    }
                                    .buttonStyle(.plain)
                                    .offset(x: 4, y: -4)
                                }
                                Text(att.shortTimeLabel)
                                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(PaperTheme.muted)
                                    .lineLimit(1)
                            }
                        }
                        if pendingAttachments.count < 6 {
                            Button {
                                showFollowupCamera = true
                            } label: {
                                VStack(spacing: 3) {
                                    Image(systemName: "plus.viewfinder")
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundStyle(PaperTheme.signalOrange)
                                        .frame(width: 56, height: 56)
                                        .background(PaperTheme.card)
                                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(PaperTheme.hairline, lineWidth: 1))
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    Text("ADD SHOT")
                                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                                        .foregroundStyle(PaperTheme.muted)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                }
            }
            HStack(spacing: 8) {
                Button {
                    showFollowupCamera = true
                } label: {
                    Image(systemName: "camera.fill")
                        .font(.body.weight(.semibold))
                        .foregroundColor(PaperTheme.ink)
                        .frame(width: 36, height: 36)
                        .background(PaperTheme.card)
                        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(PaperTheme.hairline, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(api.isSendingVerdictReply || pendingAttachments.count >= 6)

                PhotosPicker(
                    selection: $selectedPickerItems,
                    maxSelectionCount: remainingSlots,
                    matching: .images
                ) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.body.weight(.semibold))
                        .foregroundColor(PaperTheme.ink)
                        .frame(width: 36, height: 36)
                        .background(PaperTheme.card)
                        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(PaperTheme.hairline, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(api.isSendingVerdictReply || pendingAttachments.count >= 6)

                TextField("Explain or attach photos…", text: $replyText, axis: .vertical)
                    .lineLimit(1...3)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(PaperTheme.card)
                    .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(PaperTheme.hairline, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                Button {
                    let msg = replyText
                    let atts = pendingAttachments
                    replyText = ""
                    pendingAttachments = []
                    Task { await api.replyToVerification(message: msg, attachments: atts) }
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.body.weight(.bold))
                        .foregroundColor(PaperTheme.accentInk)
                        .frame(width: 36, height: 36)
                        .background(canSend ? PaperTheme.signalOrange : PaperTheme.muted)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .disabled(!canSend)
            }
            .padding(12)
        }
        .background(PaperTheme.canvas)
        .overlay(Divider(), alignment: .top)
    }
}

// MARK: - Tab 3: Life

struct TodoTab: View {
    @ObservedObject var api: APIClient
    let onOpenSettings: () -> Void

    @State private var newTodo = ""
    @State private var showAddTask = false
    @State private var addTitle = ""
    @State private var searchQuery: String = ""
    @State private var showSearch: Bool = false
    @State private var pendingEditTodo: TodoItem? = nil
    @State private var attributeFilter: String = "all" // all | urgent | shared
    @State private var showPreviousWeekDone: Bool = false
    @State private var showFullHistory: Bool = false
    @State private var askContext: AssistantContext? = nil
    @FocusState private var composerFocused: Bool

    private func priorityKey(for item: TodoItem) -> String {
        if let p = item.priority, !p.isEmpty {
            let low = p.lowercased()
            if low == "urgent" || low == "critical" { return "urgent" }
            if low == "important" || low == "high" { return "important" }
            return "normal"
        }
        if item.tier == "urgent" { return "urgent" }
        if item.tier == "important" { return "important" }
        return "normal"
    }

    private enum LifeSection: String, CaseIterable {
        case overdue, today, tomorrow, later, someday

        var stock: PaperTheme.Stock {
            switch self {
            case .overdue: return .wine
            case .today: return .blue
            case .tomorrow: return .teal
            case .later: return .plum
            case .someday: return .olive
            }
        }
    }

    private func openSections(_ items: [TodoItem], today: String, tomorrow: String) -> [LifeSection: [TodoItem]] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let visible = items.filter { item in
            if !query.isEmpty && !item.title.localizedCaseInsensitiveContains(query)
                && !item.notes.localizedCaseInsensitiveContains(query) { return false }
            switch attributeFilter {
            case "urgent": return priorityKey(for: item) == "urgent"
            case "shared": return item.sharedWithLocalValue08X == true
            default: return true
            }
        }.sorted { a, b in
            let urgentA = priorityKey(for: a) == "urgent"
            let urgentB = priorityKey(for: b) == "urgent"
            if urgentA != urgentB { return urgentA }
            if a.dueDate != b.dueDate { return a.dueDate < b.dueDate }
            return a.id > b.id
        }
        return Dictionary(grouping: visible) { item in
            let due = String(item.dueDate.trimmingCharacters(in: .whitespacesAndNewlines).prefix(10))
            if !isISODate(due) { return .someday }
            if due < today { return .overdue }
            if due == today { return .today }
            if due == tomorrow { return .tomorrow }
            return .later
        }
    }

    private func isoDate(daysFromToday offset: Int) -> String {
        let d = Calendar.current.date(byAdding: .day, value: offset, to: Date()) ?? Date()
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: d)
    }

    private func isISODate(_ raw: String) -> Bool {
        let s = String(raw.prefix(10))
        guard s.count == 10 else { return false }
        let parts = s.split(separator: "-")
        return parts.count == 3 && parts[0].count == 4 && parts[1].count == 2 && parts[2].count == 2
    }

    private func prettyDueLabel(for item: TodoItem, todayISO: String) -> (text: String, isOverdue: Bool, isToday: Bool) {
        let raw = item.dueDate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return ("", false, false) }
        let dayPart = String(raw.prefix(10))
        if isISODate(dayPart) {
            let tmrw = isoDate(daysFromToday: 1)
            let timeSuffix = (item.dueTime ?? "").isEmpty ? "" : " · \(item.dueTime!)"
            if dayPart < todayISO {
                return ("Overdue · \(DateLabelHelper.prettyDate(iso: dayPart))", true, false)
            }
            if dayPart == todayISO {
                return ("Today\(timeSuffix)", false, true)
            }
            if dayPart == tmrw {
                return ("Tomorrow\(timeSuffix)", false, false)
            }
            return ("\(DateLabelHelper.prettyDate(iso: dayPart))\(timeSuffix)", false, false)
        }
        return (raw, false, false)
    }

    private func completionDay(_ item: TodoItem) -> String {
        let raw = (item.completedAt ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.count >= 10 ? String(raw.prefix(10)) : ""
    }

    private var sevenDaysAgoISO: String {
        isoDate(daysFromToday: -7)
    }

    @ViewBuilder
    private func todoActionMenuItems(for item: TodoItem) -> some View {
        todoVerbMenu(
            api: api,
            id: item.id,
            title: item.title,
            done: item.done,
            priority: priorityKey(for: item),
            notes: item.notes,
            dueDate: item.dueDate,
            dueTime: item.dueTime ?? "",
            sharedWithLocalValue08X: item.sharedWithLocalValue08X ?? false,
            fullItem: item,
            onAsk: { askContext = AssistantContext(kind: "life", itemId: item.id, label: item.title) }
        )
    }

    private func lifeMetadata(_ item: TodoItem, due: String) -> String {
        var parts = [due]
        if let store = item.storeTag { parts.append(store) }
        if let tasks = item.subtasks, !tasks.isEmpty {
            parts.append("\(tasks.filter(\.done).count)/\(tasks.count) steps")
        }
        if item.sharedWithLocalValue08X == true { parts.append("Shared") }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ").uppercased()
    }

    private func lifeOpenRow(_ item: TodoItem, todayISO: String) -> some View {
        let due = prettyDueLabel(for: item, todayISO: todayISO)
        let metadata = lifeMetadata(item, due: due.text)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                PrecisionCheckbox(checked: item.done, accessibilityText: "Complete \(item.title)") {
                    Task { await api.toggleTodo(item.id) }
                }
                Button {
                    composerFocused = false
                    pendingEditTodo = item
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        if priorityKey(for: item) == "urgent" {
                            HStack(spacing: 5) {
                                PrecisionLED(color: PaperTheme.crimson)
                                Text("URGENT").font(PrecisionType.monoSmall.bold()).foregroundStyle(PaperTheme.crimson)
                            }
                        } else if priorityKey(for: item) == "important" {
                            HStack(spacing: 5) {
                                PrecisionLED(color: PaperTheme.amber)
                                Text("IMPORTANT").font(PrecisionType.monoSmall.bold()).foregroundStyle(PaperTheme.amber)
                            }
                        }
                        Text(item.title).font(PrecisionType.rowTitle)
                        if !item.notes.isEmpty {
                            Text(item.notes).font(.caption).foregroundStyle(PaperTheme.muted).lineLimit(2)
                        }
                        if !metadata.isEmpty {
                            Text(metadata).font(PrecisionType.monoSmall)
                                .foregroundStyle(due.isOverdue ? PaperTheme.crimson : PaperTheme.muted)
                        }
                        if item.dueWithin24h == true && !item.done {
                            MetadataPill(text: "Due <24h", icon: "clock.fill", tint: PaperTheme.crimson)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                PrecisionOverflowMenu(title: item.title) { todoActionMenuItems(for: item) }
            }
            if due.text.isEmpty {
                HStack(spacing: 6) {
                    scheduleKey("Tonight", preset: "tonight", item: item)
                    scheduleKey("Tomorrow", preset: "tomorrow", item: item)
                    scheduleKey("This Weekend", preset: "weekend", item: item)
                }
                .padding(.leading, 12)
            }
        }
        .padding(.horizontal, 6).padding(.vertical, 8)
        .precisionBand()
        .contextMenu { todoActionMenuItems(for: item) }
    }

    private func scheduleKey(_ title: String, preset: String, item: TodoItem) -> some View {
        PrecisionHardwareKey(title: title) {
            Task { await api.snoozeTodo(item.id, preset: preset) }
        }
    }

    private func lifeCompletedQuietRow(_ item: TodoItem, dayTag: String = "") -> some View {
        HStack(spacing: 8) {
            PrecisionCheckbox(checked: true, accessibilityText: "Reopen \(item.title)") {
                Task { await api.toggleTodo(item.id) }
            }
            Text(item.title).font(PrecisionType.rowTitle).strikethrough()
            Spacer()
            if !dayTag.isEmpty { Text(dayTag.uppercased()).font(PrecisionType.monoSmall) }
        }
        .foregroundStyle(PaperTheme.muted)
        .padding(.leading, 6).padding(.trailing, 16).padding(.vertical, 4)
        .precisionBand()
        .contextMenu { todoActionMenuItems(for: item) }
    }

    private func filterKey(_ label: String, count: Int, key: String) -> some View {
        let selected = attributeFilter == key
        let stock: PaperTheme.Stock = key == "urgent" ? .wine : (key == "shared" ? .plum : .blue)
        return Button {
            composerFocused = false
            attributeFilter = key
        } label: {
            HStack(spacing: 4) {
                if key == "urgent" { PrecisionLED(color: selected ? PaperTheme.goldenrod : PaperTheme.crimson) }
                Text(label.uppercased()).font(PrecisionType.eyebrow)
                Text("\(count)").font(PrecisionType.monoReadout)
            }
            .lineLimit(1).minimumScaleFactor(0.75)
            .foregroundStyle(selected ? stock.ink : PaperTheme.ink)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(selected ? stock.tile : stock.paper)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func presentAdd(_ title: String) {
        composerFocused = false
        addTitle = title
        showAddTask = true
    }

    var body: some View {
        // Combine active todos + any unsorted triage todos (deduped) so newly added tasks never vanish
        let baseTodos = api.status?.todos ?? []
        let triageTodos = api.status?.triage?.todos ?? []
        let existingIds = Set(baseTodos.map(\.id))
        let allTodos = baseTodos + triageTodos.filter { !existingIds.contains($0.id) }

        let todayISO = api.status?.today ?? APIClient.localTodayString()
        let cutoff7 = sevenDaysAgoISO

        let allOpen = allTodos.filter { !$0.done }
        let urgentCount = allOpen.filter { priorityKey(for: $0) == "urgent" }.count
        let sharedCount = allOpen.filter { $0.sharedWithLocalValue08X == true }.count

        let sections = openSections(allOpen, today: todayISO, tomorrow: isoDate(daysFromToday: 1))

        let completedAll = allTodos.filter(\.done)
        let completedToday = completedAll
            .filter { completionDay($0) == todayISO }
            .sorted { ($0.completedAt ?? "") > ($1.completedAt ?? "") }
        let completedPrev7 = completedAll
            .filter {
                let d = completionDay($0)
                return !d.isEmpty && d < todayISO && d >= cutoff7
            }
            .sorted { ($0.completedAt ?? "") > ($1.completedAt ?? "") }
        let completedOlderCount = completedAll.count - completedToday.count - completedPrev7.count

        NavigationStack {
            ZStack {
                ScrollView {
                    VStack(spacing: 0) {
                        HStack(spacing: 0) {
                            filterKey("All", count: allOpen.count, key: "all")
                            filterKey("Urgent", count: urgentCount, key: "urgent")
                            filterKey("Shared", count: sharedCount, key: "shared")
                            PrecisionHardwareKey(title: "+ ADD") { presentAdd("") }
                                .padding(.horizontal, 8)
                        }
                        .precisionBand(PaperTheme.Stock.blue.paper)
                        HStack(spacing: 8) {
                            TextField("Add a task…", text: $newTodo)
                                .font(.subheadline)
                                .focused($composerFocused)
                                .submitLabel(.next)
                                .onSubmit { presentAdd(newTodo) }
                            PrecisionHardwareKey(title: "+") { presentAdd(newTodo) }
                                .accessibilityLabel("Add task")
                        }
                        .padding(.horizontal, 14)
                        .precisionBand()

                        // Optional search field when toggled or active
                        if showSearch || !searchQuery.isEmpty {
                            HStack(spacing: 8) {
                                Image(systemName: "magnifyingglass").foregroundColor(PaperTheme.muted)
                                TextField("Search life tasks…", text: $searchQuery)
                                    .font(.subheadline)
                                    .submitLabel(.done)
                                if !searchQuery.isEmpty {
                                    Button { searchQuery = "" } label: {
                                        Image(systemName: "xmark.circle.fill").foregroundColor(PaperTheme.muted)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .precisionBand()
                        }

                        if sections.isEmpty {
                            VStack(spacing: 8) {
                                Image(systemName: attributeFilter == "all" && searchQuery.isEmpty ? "sparkles" : "magnifyingglass")
                                    .font(.title2)
                                    .foregroundColor(PaperTheme.ink)
                                Text(attributeFilter == "all" && searchQuery.isEmpty ? "Nothing weighing on your mind" : "No matching tasks")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(PaperTheme.ink)
                                Text(attributeFilter == "all" && searchQuery.isEmpty ? "Add errands, appointments, or quick reminders above." : "Try clearing the filter or search.")
                                    .font(.caption)
                                    .foregroundColor(PaperTheme.muted)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 26)
                            .padding(.horizontal, 18)
                            .precisionBand()
                        } else {
                            ForEach(LifeSection.allCases, id: \.self) { section in
                                if let items = sections[section] {
                                    PrecisionSectionHeading(title: section.rawValue, count: items.count, stock: section.stock)
                                    ForEach(items) { item in
                                        lifeOpenRow(item, todayISO: todayISO)
                                    }
                                }
                            }
                        }

                        // 4. 3-Tier Completed Lifecycle (shown under "All")
                        if attributeFilter == "all" {
                            if !completedToday.isEmpty {
                                PrecisionSectionHeading(title: "Completed today", count: completedToday.count, stock: .forest)
                                ForEach(completedToday) { item in
                                    lifeCompletedQuietRow(item)
                                }
                            }
                            if !completedPrev7.isEmpty {
                                DisclosureGroup(isExpanded: $showPreviousWeekDone) {
                                    VStack(spacing: 0) {
                                        ForEach(completedPrev7) { item in
                                            lifeCompletedQuietRow(item, dayTag: DateLabelHelper.prettyDate(iso: completionDay(item)))
                                        }
                                    }
                                } label: {
                                    PrecisionSectionHeading(title: "Previous 7 days", count: completedPrev7.count)
                                }
                            }

                            if !completedAll.isEmpty {
                                Button {
                                    showFullHistory = true
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "clock.arrow.circlepath")
                                            .font(.caption)
                                        Text(completedOlderCount > 0 ? "See Full History (\(completedAll.count))" : "See Full History")
                                            .font(.caption.weight(.semibold))
                                    }
                                    .foregroundColor(PaperTheme.muted)
                                    .padding(.vertical, 6)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .sheet(isPresented: $showAddTask) {
                UniversalAddTaskSheet(api: api, initialKind: .life, initialTitle: addTitle) {
                    if !addTitle.isEmpty { newTodo = "" }
                }
            }
            .sheet(item: $pendingEditTodo) { editItem in
                TodoEditorSheet(api: api, todo: editItem)
            }
            .sheet(isPresented: $showFullHistory) {
                CompletedLifeHistorySheet(api: api)
            }
            .sheet(item: $askContext) { ctx in
                AskChoreLockSheet(api: api, context: ctx)
            }
            .pagePaper(.blue)
            .navigationTitle("Life")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text(DateLabelHelper.todayShort)
                        .font(.subheadline.bold())
                        .foregroundColor(PaperTheme.muted)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    LiquidGlassCircleButton(systemName: showSearch ? "xmark" : "magnifyingglass") {
                        withAnimation(.easeOut(duration: 0.16)) {
                            showSearch.toggle()
                            if !showSearch { searchQuery = "" }
                        }
                    }
                    Button(action: onOpenSettings) { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { composerFocused = false }
                        .font(.subheadline.weight(.semibold))
                }
            }
            .refreshable { await api.refresh() }
        }
    }
}

struct LifeAddPopup: View {
    let title: String
    let onMakeChore: (_ isoDate: String, _ dueTime: String) -> Void
    let onSaveLife: (_ priority: String) -> Void
    let onCancel: () -> Void

    @State private var step: Int = 0 // 0 = Set as Chore? Yes/No, 1 = Priority (No), 2 = Chore Date (Yes)
    @State private var choreDate: Date = Calendar.current.date(byAdding: .day, value: 2, to: Date()) ?? Date()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(step == 0 ? "Set as Chore?" : (step == 1 ? "Select Priority" : "Chore Due Date"))
                        .font(.headline)
                        .foregroundColor(PaperTheme.ink)
                    Text(title)
                        .font(.caption)
                        .foregroundColor(PaperTheme.muted)
                        .lineLimit(2)
                }
                Spacer()
                Button(action: onCancel) {
                    Image(systemName: "xmark")
                        .font(.caption.bold())
                        .foregroundColor(PaperTheme.muted)
                        .frame(width: 28, height: 28)
                        .background(PaperTheme.elevated)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }

            if step == 0 {
                Text("Important items (like rotating tires) become tracked chores with points and penalties if missed.")
                    .font(.caption)
                    .foregroundColor(PaperTheme.muted)
                HStack(spacing: 10) {
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) { step = 2 }
                    } label: {
                        Text("Yes · Make Chore")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(PaperTheme.accentFill)
                            .foregroundColor(PaperTheme.accentInk)
                            .cornerRadius(12)
                    }
                    .buttonStyle(.plain)

                    Button {
                        withAnimation(.easeOut(duration: 0.16)) { step = 1 }
                    } label: {
                        Text("No · Life Task")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(PaperTheme.elevated)
                            .foregroundColor(PaperTheme.ink)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(PaperTheme.cardBorder))
                            .cornerRadius(12)
                    }
                    .buttonStyle(.plain)
                }
            } else if step == 1 {
                VStack(spacing: 8) {
                    Button { onSaveLife("urgent") } label: {
                        HStack {
                            Image(systemName: "flame.fill").foregroundColor(PaperTheme.crimson)
                            Text("Urgent").font(.subheadline.weight(.semibold)).foregroundColor(PaperTheme.ink)
                            Spacer()
                            Text("24 hours").font(.caption).foregroundColor(PaperTheme.crimson)
                        }
                        .padding(12)
                        .background(PaperTheme.crimson.opacity(0.12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(PaperTheme.crimson.opacity(0.35)))
                        .cornerRadius(12)
                    }
                    .buttonStyle(.plain)

                    Button { onSaveLife("important") } label: {
                        HStack {
                            Image(systemName: "flag.fill").foregroundColor(PaperTheme.amber)
                            Text("Important").font(.subheadline.weight(.semibold)).foregroundColor(PaperTheme.ink)
                            Spacer()
                            Text("48 hours").font(.caption).foregroundColor(PaperTheme.amber)
                        }
                        .padding(12)
                        .background(PaperTheme.amber.opacity(0.12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(PaperTheme.amber.opacity(0.35)))
                        .cornerRadius(12)
                    }
                    .buttonStyle(.plain)

                    Button { onSaveLife("normal") } label: {
                        HStack {
                            Image(systemName: "calendar").foregroundColor(PaperTheme.muted)
                            Text("Normal").font(.subheadline.weight(.semibold)).foregroundColor(PaperTheme.ink)
                            Spacer()
                            Text("By Saturday").font(.caption).foregroundColor(PaperTheme.muted)
                        }
                        .padding(12)
                        .background(PaperTheme.elevated)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(PaperTheme.cardBorder))
                        .cornerRadius(12)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                DatePicker("Due Date", selection: $choreDate, in: Date()..., displayedComponents: .date)
                    .datePickerStyle(.compact)
                    .tint(PaperTheme.accent)
                Button {
                    let fmt = DateFormatter()
                    fmt.dateFormat = "yyyy-MM-dd"
                    onMakeChore(fmt.string(from: choreDate), "14:00")
                } label: {
                    Text("Add to Chores")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(PaperTheme.accentFill)
                        .foregroundColor(PaperTheme.accentInk)
                        .cornerRadius(12)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .liquidGlassCard(cornerRadius: 20)
        .padding(.horizontal, 24)
    }
}

struct TodoDuePopup: View {
    let title: String
    let onSave: (String, String, String, Bool) -> Void
    let onSkip: () -> Void

    // M=2, T=3, W=4, Th=5, F=6, S=7, Su=1 (Apple Calendar weekday numbering)
    private let days: [(label: String, weekday: Int)] = [
        ("M", 2), ("T", 3), ("W", 4), ("Th", 5), ("F", 6), ("S", 7), ("Su", 1)
    ]
    private let times: [(label: String, hhmm: String)] = [
        ("AM", "10:00"), ("Lunch", "12:30"), ("PM", "14:00")
    ]

    @State private var selectedDayIdx: Int? = nil
    @State private var selectedTimeIdx: Int? = nil
    @State private var addToChores = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Add due-date/time?")
                    .font(.headline)
                    .foregroundColor(PaperTheme.ink)
                Spacer()
                Button("Skip", action: onSkip)
                    .font(.subheadline.bold())
                    .foregroundColor(PaperTheme.muted)
            }

            Text(title)
                .font(.subheadline)
                .foregroundColor(PaperTheme.muted)

            // Day pills: M T W Th F S Su
            HStack(spacing: 6) {
                ForEach(Array(days.enumerated()), id: \.offset) { idx, d in
                    let sel = selectedDayIdx == idx
                    Button {
                        selectedDayIdx = sel ? nil : idx
                    } label: {
                        Text(d.label)
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity, minHeight: 38)
                            .background(sel ? PaperTheme.terracotta : PaperTheme.canvas)
                            .foregroundColor(sel ? .white : PaperTheme.ink)
                            .cornerRadius(10)
                    }
                }
            }

            // Time pills: AM, Lunch, PM
            HStack(spacing: 8) {
                ForEach(Array(times.enumerated()), id: \.offset) { idx, t in
                    let sel = selectedTimeIdx == idx
                    Button {
                        selectedTimeIdx = sel ? nil : idx
                    } label: {
                        Text(t.label)
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity, minHeight: 38)
                            .background(sel ? PaperTheme.sage : PaperTheme.canvas)
                            .foregroundColor(sel ? .white : PaperTheme.ink)
                            .cornerRadius(10)
                    }
                }
            }

            Toggle("Also add to Chores list", isOn: $addToChores)
                .tint(PaperTheme.sage)
                .font(.subheadline)

            Button {
                let dayLabel = selectedDayIdx.map { days[$0].label } ?? ""
                let timeLabel = selectedTimeIdx.map { times[$0].label } ?? ""
                let hhmm = selectedTimeIdx.map { times[$0].hhmm } ?? "10:00"
                let combined = [dayLabel, timeLabel].filter { !$0.isEmpty }.joined(separator: " · ")
                let isoDate = selectedDayIdx.map { nextDateISO(forWeekday: days[$0].weekday) } ?? ""
                onSave(combined, isoDate, hhmm, addToChores)
            } label: {
                Text("Save")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .tint(PaperTheme.terracotta)
        }
        .padding(20)
        .background(PaperTheme.card)
        .cornerRadius(22)
        .padding(.horizontal, 24)
    }

    private func nextDateISO(forWeekday targetWeekday: Int) -> String {
        let cal = Calendar.current
        let today = Date()
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        for offset in 0..<7 {
            if let cand = cal.date(byAdding: .day, value: offset, to: today),
               cal.component(.weekday, from: cand) == targetWeekday {
                return df.string(from: cand)
            }
        }
        return df.string(from: today)
    }
}

// MARK: - Settings Sheet & Triage Sheet

struct SettingsSheet: View {
    @ObservedObject var api: APIClient
    @ObservedObject var geo: LocationGeofenceManager
    @Environment(\.dismiss) private var dismiss
    @State private var showOffDaySheet = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Off-Day & Sick Day") {
                    let od = api.status?.offDayStatus
                    Text("Off-Day Passes: \(od?.weekUsed ?? 0)/\(od?.weekLimit ?? 2) this week · \(od?.monthUsed ?? 0)/\(od?.monthLimit ?? 7) this month")
                        .font(.caption)
                        .foregroundColor(PaperTheme.muted)
                    Button {
                        showOffDaySheet = true
                    } label: {
                        Label(od?.activeToday == true ? "Off Day Active Today" : "Take Off Day / Sick Day", systemImage: "bed.double.fill")
                    }
                }
                .listRowBackground(PaperTheme.Stock.teal.paper)
                Section("Server") {
                    TextField("https://LocalValue01X", text: $api.serverURL)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                }
                .listRowBackground(PaperTheme.Stock.blue.paper)
                Section("Locations") {
                    HStack {
                        Text("Location Access")
                        Spacer()
                        Text(geo.authorizationLabel)
                            .font(.caption)
                            .foregroundColor(geo.isAlwaysAuthorized ? PaperTheme.accent : PaperTheme.amber)
                    }
                    Button("Enable Location Access") {
                        geo.requestPermission()
                        if let locs = api.status?.locations { geo.syncRegions(locs) }
                    }
                    if let home = api.status?.locations.first(where: { $0.triggerType == "home" }) {
                        Text("Home: \(home.address.isEmpty ? home.name : home.address)")
                            .font(.caption).foregroundColor(PaperTheme.muted)
                    } else {
                        Text("Home: Not set")
                            .font(.caption).foregroundColor(PaperTheme.amber)
                    }
                    Button {
                        geo.captureCurrentLocation { result in
                            Task { @MainActor in
                                switch result {
                                case .success(let coord):
                                    await api.saveHomeLocation(latitude: coord.latitude, longitude: coord.longitude)
                                    if let locs = api.status?.locations { geo.syncRegions(locs) }
                                case .failure(let err):
                                    api.errorMessage = err.localizedDescription
                                }
                            }
                        }
                    } label: {
                        HStack {
                            Text(geo.isCapturingHome ? "Getting GPS Location..." : "Set Current Location as Home")
                            if geo.isCapturingHome {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(geo.isCapturingHome)
                    Text("Saved locations: \(api.status?.locations.count ?? 0) · Monitored: \(geo.monitoredCount)")
                        .font(.caption).foregroundColor(PaperTheme.muted)
                    Text("90-min absence · 10 AM return · 15-min grace")
                        .font(.caption)
                        .foregroundColor(PaperTheme.muted)
                }
                .listRowBackground(PaperTheme.Stock.forest.paper)
                Section("Archived Lists") {
                    let archived = api.status?.archivedLists ?? []
                    if archived.isEmpty {
                        Text("None").font(.caption).foregroundColor(PaperTheme.muted)
                    } else {
                        ForEach(archived) { a in
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(a.name) (\(String(a.archivedAt.prefix(10))))").font(.subheadline.bold())
                                Text(a.items.map(\.name).joined(separator: ", "))
                                    .font(.caption).foregroundColor(PaperTheme.muted)
                            }
                        }
                    }
                }
                .listRowBackground(PaperTheme.Stock.clay.paper)
                Section("Appearance") {
                    Picker("Theme", selection: Binding(
                        get: { UserDefaults.standard.string(forKey: "chorelock_appearance_mode") ?? "light" },
                        set: { val in
                            let acc = UserDefaults.standard.string(forKey: "chorelock_accent_theme") ?? "forest"
                            Task { await api.updateAppearanceSettings(accentTheme: acc, appearanceMode: val) }
                        }
                    )) {
                        Text("Obsidian (Dark)").tag("dark")
                        Text("Parchment (Light)").tag("light")
                        Text("System").tag("system")
                    }
                    Picker("Accent Color", selection: Binding(
                        get: { UserDefaults.standard.string(forKey: "chorelock_accent_theme") ?? "forest" },
                        set: { val in
                            let mode = UserDefaults.standard.string(forKey: "chorelock_appearance_mode") ?? "light"
                            Task { await api.updateAppearanceSettings(accentTheme: val, appearanceMode: mode) }
                        }
                    )) {
                        Text("Forest & Gold").tag("forest")
                        Text("Sage").tag("sage")
                        Text("Monochrome").tag("mono")
                        Text("Steel Teal").tag("teal")
                    }
                }
                .listRowBackground(PaperTheme.Stock.gold.paper)
                Section("Phone Lockout") {
                    Text("Starts 15 minutes after you return home on Wi-Fi, after 10 AM and at least 90 minutes away. If home presence can’t be confirmed, your phone stays unlocked.")
                        .font(.footnote)
                }
                .listRowBackground(PaperTheme.Stock.wine.paper)
                Section("History") {
                    NavigationLink {
                        ActivityHistorySheet(events: api.status?.auditEvents ?? [])
                    } label: {
                        Label("Notification & Activity History", systemImage: "clock.arrow.circlepath")
                    }
                }
                .listRowBackground(PaperTheme.Stock.teal.paper)
            }
            .scrollContentBackground(.hidden)
            .background(ParchmentSurface(base: PaperTheme.canvas).ignoresSafeArea())
            .toolbarBackground(PaperTheme.canvas, for: .navigationBar)
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showOffDaySheet) {
                OffDaySheet(api: api)
            }
        }
    }
}

struct ReschedulePopout: View {
    @ObservedObject var api: APIClient
    let chore: Chore
    let onDismiss: () -> Void

    @State private var selectedOffset: Int = 1
    @State private var useCustomDate: Bool = false
    @State private var customDate: Date = Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()
    @State private var dateMode: String = "start"
    @State private var selectedTime: String = "10:00"
    @State private var showClockPicker: Bool = false
    @State private var isSubmitting = false
    @State private var errorText: String?

    struct TimeSlot: Hashable {
        let label: String
        let value: String
    }

    static let halfHourSlots: [TimeSlot] = {
        var out: [TimeSlot] = []
        for hour in 6...22 {
            for min in [0, 30] {
                if hour == 22 && min == 30 { continue }
                let h12 = hour % 12 == 0 ? 12 : hour % 12
                let ampm = hour < 12 ? "AM" : "PM"
                let lbl = String(format: "%d:%02d %@", h12, min, ampm)
                let val = String(format: "%02d:%02d", hour, min)
                out.append(TimeSlot(label: lbl, value: val))
            }
        }
        return out
    }()

    private struct DayOption: Identifiable {
        let id: Int       // 1...6
        let iso: String   // YYYY-MM-DD
        let weekday: String
        let dayNum: String
    }

    private var options: [DayOption] {
        let cal = Calendar.current
        let isoFmt = DateFormatter()
        isoFmt.dateFormat = "yyyy-MM-dd"
        let wdFmt = DateFormatter()
        wdFmt.dateFormat = "EEE"
        let numFmt = DateFormatter()
        numFmt.dateFormat = "d"
        return (1...6).compactMap { offset in
            guard let d = cal.date(byAdding: .day, value: offset, to: Date()) else { return nil }
            return DayOption(
                id: offset,
                iso: isoFmt.string(from: d),
                weekday: wdFmt.string(from: d),
                dayNum: numFmt.string(from: d)
            )
        }
    }

    private var resolvedTargetISO: String {
        if useCustomDate {
            let fmt = DateFormatter()
            fmt.dateFormat = "yyyy-MM-dd"
            return fmt.string(from: customDate)
        }
        return (options.first(where: { $0.id == selectedOffset }) ?? options.first)?.iso ?? ""
    }

    private var resolvedLabel: String {
        let timeDisp = ReschedulePopout.halfHourSlots.first(where: { $0.value == selectedTime })?.label ?? selectedTime
        if useCustomDate {
            let fmt = DateFormatter()
            fmt.dateFormat = "MMM d"
            return "\(fmt.string(from: customDate)) · \(timeDisp)"
        }
        if let picked = options.first(where: { $0.id == selectedOffset }) ?? options.first {
            return "\(picked.weekday) \(picked.dayNum) · \(timeDisp)"
        }
        return timeDisp
    }

    var body: some View {
        let moves7 = api.status?.reschedulePattern?.movesLast7Days ?? (api.status?.pacing.reschedulesUsedThisWeek ?? 0)
        let chronic = api.status?.reschedulePattern?.chronicAlert == true

        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Move Date & Time")
                            .font(.title3.bold())
                            .foregroundColor(PaperTheme.ink)
                        Text(chore.title)
                            .font(.subheadline)
                            .foregroundColor(PaperTheme.muted)
                            .lineLimit(2)
                    }
                    Spacer()
                    Button { onDismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.caption.bold())
                            .foregroundColor(PaperTheme.muted)
                            .frame(width: 28, height: 28)
                            .background(PaperTheme.card)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(PaperTheme.cardBorder))
                    }
                    .buttonStyle(.plain)
                }

                if chore.isDailyNonMaintenanceEssential {
                    Text("Daily essential — complete today or use Sick Day")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(PaperTheme.ink)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(PaperTheme.elevated)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(PaperTheme.cardBorder))
                        .cornerRadius(12)
                    Button("Close") { onDismiss() }
                        .buttonStyle(.borderedProminent)
                        .tint(PaperTheme.sage)
                        .frame(maxWidth: .infinity)
                } else {
                HStack(spacing: 6) {
                    Image(systemName: chronic ? "exclamationmark.triangle.fill" : "calendar")
                        .foregroundColor(chronic ? PaperTheme.crimson : PaperTheme.terracotta)
                    Text(chronic ? "Pattern flagged to you & LocalValue08X (\(moves7) moves this week)" : "\(moves7) moves logged in last 7 days")
                        .font(.caption.bold())
                        .foregroundColor(chronic ? PaperTheme.crimson : PaperTheme.muted)
                }

                DateModeToggle(mode: $dateMode)

                HStack(spacing: 6) {
                    ForEach(options) { opt in
                        let isSel = !useCustomDate && opt.id == selectedOffset
                        Button {
                            useCustomDate = false
                            selectedOffset = opt.id
                        } label: {
                            VStack(spacing: 3) {
                                Text(opt.weekday)
                                    .font(.caption2.bold())
                                Text(opt.dayNum)
                                    .font(.subheadline.bold())
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(isSel ? PaperTheme.terracotta : PaperTheme.card)
                            .foregroundColor(isSel ? .white : PaperTheme.ink)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(isSel ? Color.clear : PaperTheme.cardBorder))
                            .cornerRadius(10)
                        }
                        .buttonStyle(.plain)
                    }
                }

                // AM / Lunch / PM + Clock/Calendar icon for dates > 6 days & 30-min time increments
                HStack(spacing: 8) {
                    ForEach([("AM", "10:00"), ("Lunch", "12:30"), ("PM", "15:00")], id: \.0) { lbl, val in
                        let isSel = selectedTime == val
                        Button(lbl) {
                            selectedTime = val
                        }
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(isSel ? PaperTheme.sage : PaperTheme.card)
                        .foregroundColor(isSel ? .white : PaperTheme.ink)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(isSel ? Color.clear : PaperTheme.cardBorder))
                        .cornerRadius(10)
                        .buttonStyle(.plain)
                    }

                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showClockPicker.toggle()
                        }
                    } label: {
                        Image(systemName: "clock.badge.checkmark")
                            .font(.subheadline.bold())
                            .frame(width: 40, height: 34)
                            .background((showClockPicker || useCustomDate) ? PaperTheme.terracotta : PaperTheme.card)
                            .foregroundColor((showClockPicker || useCustomDate) ? .white : PaperTheme.ink)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(PaperTheme.cardBorder))
                            .cornerRadius(10)
                    }
                    .buttonStyle(.plain)
                }

                if showClockPicker {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Custom Date")
                                .font(.caption.bold())
                                .foregroundColor(PaperTheme.muted)
                            Spacer()
                            DatePicker("", selection: Binding(
                                get: { customDate },
                                set: {
                                    customDate = $0
                                    useCustomDate = true
                                }
                            ), in: Date()..., displayedComponents: .date)
                            .labelsHidden()
                            .tint(PaperTheme.terracotta)
                        }
                        HStack {
                            Text("Exact Time (30m)")
                                .font(.caption.bold())
                                .foregroundColor(PaperTheme.muted)
                            Spacer()
                            Picker("Time", selection: $selectedTime) {
                                ForEach(ReschedulePopout.halfHourSlots, id: \.value) { slot in
                                    Text(slot.label).tag(slot.value)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(PaperTheme.terracotta)
                        }
                    }
                    .padding(10)
                    .background(PaperTheme.card)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(PaperTheme.cardBorder))
                    .cornerRadius(12)
                }

                if let err = errorText {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(PaperTheme.crimson)
                }

                Button {
                    let iso = resolvedTargetISO
                    guard !iso.isEmpty else { return }
                    isSubmitting = true
                    errorText = nil
                    Task {
                        let err = await api.rescheduleChore(chore, targetDate: iso, dateMode: dateMode, dueTime: selectedTime)
                        isSubmitting = false
                        if let err {
                            errorText = err
                        } else {
                            onDismiss()
                        }
                    }
                } label: {
                    HStack {
                        if isSubmitting { ProgressView().tint(.white) }
                        Text("\(dateMode == "due" ? "Due" : "Start") \(resolvedLabel)")
                            .font(.subheadline.bold())
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(PaperTheme.sage)
                .disabled(isSubmitting)
                }
            }
            .padding(18)
            .liquidGlassCard(cornerRadius: 24)
            .padding(.horizontal, 18)
        }
        .onAppear {
            dateMode = chore.dateMode ?? "start"
        }
    }
}

struct ChoreDetailSheet: View {
    @ObservedObject var api: APIClient
    let choreId: Int
    let onPhotoTap: (Chore, Bool) -> Void
    let onReschedule: (Chore) -> Void
    let onReason: (Chore) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var newSubtaskTitle = ""
    @State private var showTimerSheet = false

    private var chore: Chore? {
        api.status?.chores.first(where: { $0.id == choreId })
    }

    private func timerButtonTitle(for chore: Chore) -> String {
        let mins = chore.durationMinutes ?? 0
        return mins > 0 ? "Start \(mins)m Timer" : "Start Timer"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                LiquidGlassBackdrop()
                if let chore {
                    let subs = chore.subtasks ?? []
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(chore.title)
                                    .font(.title3.bold())
                                    .foregroundColor(PaperTheme.ink)
                                HStack(spacing: 6) {
                                    if chore.dueWithin24h == true && !chore.completedToday {
                                        MetadataPill(text: "Due <24h", icon: "clock.fill", tint: PaperTheme.crimson)
                                    }
                                    if chore.normalizedPriority == "urgent" {
                                        MetadataPill(text: "Urgent", icon: "flame.fill", tint: PaperTheme.crimson)
                                    } else if chore.normalizedPriority == "important" {
                                        MetadataPill(text: "Important", icon: "flag.fill", tint: PaperTheme.amber)
                                    } else {
                                        MetadataPill(text: "Normal", icon: "circle", tint: PaperTheme.muted)
                                    }
                                    if chore.offDayShifted == true, let to = chore.shiftedTo, !to.isEmpty {
                                        MetadataPill(text: "Shifted to \(to)", icon: "calendar", tint: PaperTheme.sage)
                                    }
                                }
                                if !chore.description.isEmpty {
                                    Text(chore.description)
                                        .font(.subheadline)
                                        .foregroundColor(PaperTheme.muted)
                                }
                                if let hint = chore.cameraHint, !hint.isEmpty {
                                    HStack(alignment: .top, spacing: 8) {
                                        Image(systemName: "camera.viewfinder")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(PaperTheme.accent)
                                            .padding(.top, 2)
                                        Text(hint)
                                            .font(.caption)
                                            .foregroundColor(PaperTheme.ink)
                                    }
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(PaperTheme.elevated)
                                    .cornerRadius(10)
                                }
                                if let note = chore.note, !note.isEmpty {
                                    HStack(alignment: .top, spacing: 8) {
                                        Image(systemName: "note.text")
                                            .font(.caption.weight(.semibold))
                                            .foregroundColor(PaperTheme.amber)
                                            .padding(.top, 2)
                                        Text(note)
                                            .font(.caption)
                                            .foregroundColor(PaperTheme.ink)
                                    }
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(PaperTheme.elevated)
                                    .cornerRadius(10)
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .liquidGlassCard(cornerRadius: 16)

                            // Editable Subtasks List
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Label("Subtasks", systemImage: "checklist")
                                        .font(.subheadline.bold())
                                        .foregroundColor(PaperTheme.ink)
                                    Spacer()
                                    if !subs.isEmpty {
                                        Text("\(subs.filter(\.doneToday).count)/\(subs.count)")
                                            .font(.caption.bold())
                                            .monospacedDigit()
                                            .foregroundColor(PaperTheme.muted)
                                    }
                                }

                                if !subs.isEmpty {
                                    ForEach(subs) { sub in
                                        HStack(spacing: 10) {
                                            Button {
                                                Task { await api.toggleSubtask(choreId: chore.id, subtaskId: sub.id) }
                                            } label: {
                                                Image(systemName: sub.doneToday ? "checkmark.circle.fill" : "circle")
                                                    .font(.title3)
                                                    .foregroundColor(sub.doneToday ? PaperTheme.sage : PaperTheme.muted)
                                            }
                                            .buttonStyle(.plain)

                                            Text(sub.title)
                                                .font(.subheadline)
                                                .strikethrough(sub.doneToday)
                                                .foregroundColor(sub.doneToday ? PaperTheme.muted : PaperTheme.ink)
                                                .frame(maxWidth: .infinity, alignment: .leading)

                                            Button {
                                                Task { await api.deleteSubtask(choreId: chore.id, subtaskId: sub.id) }
                                            } label: {
                                                Image(systemName: "trash")
                                                    .font(.caption)
                                                    .foregroundColor(PaperTheme.crimson.opacity(0.75))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                        .padding(.vertical, 4)
                                    }
                                }

                                HStack(spacing: 8) {
                                    TextField("Add subtask...", text: $newSubtaskTitle)
                                        .textFieldStyle(.roundedBorder)
                                        .font(.subheadline)
                                    Button {
                                        let t = newSubtaskTitle
                                        newSubtaskTitle = ""
                                        Task { await api.addSubtask(choreId: chore.id, title: t) }
                                    } label: {
                                        Image(systemName: "plus")
                                            .font(.subheadline.bold())
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(PaperTheme.terracotta)
                                    .disabled(newSubtaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                }
                            }
                            .padding(14)
                            .liquidGlassCard(cornerRadius: 16)

                            // Focus Timer
                            Button {
                                showTimerSheet = true
                            } label: {
                                Label(timerButtonTitle(for: chore), systemImage: "timer")
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                            }
                            .buttonStyle(.bordered)
                            .tint(PaperTheme.accent)
                            .accessibilityLabel(timerButtonTitle(for: chore))

                            // Quick Action Bar
                            HStack(spacing: 10) {
                                if !chore.completedToday {
                                    Button {
                                        if chore.requireBeforeAfter == true && chore.hasBeforePhoto != true {
                                            onPhotoTap(chore, true)
                                        } else if chore.requirePhoto {
                                            onPhotoTap(chore, false)
                                        } else {
                                            Task {
                                                await api.completeChore(chore)
                                                dismiss()
                                            }
                                        }
                                    } label: {
                                        Label(chore.requirePhoto ? "Verify Photo" : "Mark Done", systemImage: chore.requirePhoto ? "camera.fill" : "checkmark.circle.fill")
                                            .font(.subheadline.bold())
                                            .frame(maxWidth: .infinity)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(PaperTheme.sage)
                                }

                                if chore.isDailyNonMaintenanceEssential {
                                    Text("Daily essential — complete today or use Sick Day")
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(PaperTheme.muted)
                                        .multilineTextAlignment(.center)
                                        .frame(maxWidth: .infinity)
                                } else {
                                    Button {
                                        onReschedule(chore)
                                    } label: {
                                        Label("Move", systemImage: "calendar.badge.clock")
                                            .font(.subheadline.bold())
                                    }
                                    .buttonStyle(.bordered)
                                    .tint(PaperTheme.terracotta)
                                }

                                if !chore.completedToday && chore.requirePhoto {
                                    Button {
                                        onReason(chore)
                                    } label: {
                                        Image(systemName: "text.bubble")
                                            .font(.subheadline.bold())
                                    }
                                    .buttonStyle(.bordered)
                                    .tint(PaperTheme.ink)
                                }
                            }
                        }
                        .padding()
                    }
                }
            }
            .navigationTitle("Room Checklist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .sheet(isPresented: $showTimerSheet) {
            if let chore {
                TaskTimerSheet(
                    title: chore.title, choreID: chore.id, occurrence: APIClient.localTodayString(),
                    initialMinutes: (chore.durationMinutes ?? 0) > 0 ? (chore.durationMinutes ?? 5) : 5,
                    onMarkDone: chore.requirePhoto ? nil : ({ Task { await api.completeChore(chore) } })
                )
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct ChoreReasonPopout: View {
    @ObservedObject var api: APIClient
    let chore: Chore
    let onDismiss: () -> Void
    @State private var noteText = ""
    @State private var replyText: String?
    @State private var isSubmitting = false
    @State private var pendingPhoto: UIImage? = nil
    @State private var showCamera = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Reason / Dispute Photo")
                            .font(.title3.bold())
                            .foregroundColor(PaperTheme.ink)
                        Text(chore.title)
                            .font(.caption)
                            .foregroundColor(PaperTheme.muted)
                    }
                    Spacer()
                    Button { onDismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.caption.bold())
                            .foregroundColor(PaperTheme.muted)
                            .frame(width: 28, height: 28)
                            .background(PaperTheme.card)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }

                Text("Give factual context (e.g. toothbrush/soap belong on the counter). Excuses get rejected.")
                    .font(.caption)
                    .foregroundColor(PaperTheme.muted)

                TextField("Explain what's in the photo...", text: $noteText, axis: .vertical)
                    .lineLimit(2...4)
                    .textFieldStyle(.roundedBorder)

                HStack(spacing: 10) {
                    Button {
                        showCamera = true
                    } label: {
                        Label(pendingPhoto == nil ? "Attach Follow-Up Photo" : "Retake Photo", systemImage: "camera")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .tint(PaperTheme.accent)

                    if let img = pendingPhoto {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 34, height: 34)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        Button { pendingPhoto = nil } label: {
                            Image(systemName: "xmark.circle.fill").foregroundColor(PaperTheme.muted)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }

                if let reply = replyText {
                    Text(reply)
                        .font(.caption.bold())
                        .foregroundColor(PaperTheme.crimson)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(PaperTheme.crimson.opacity(0.10))
                        .cornerRadius(10)
                }

                Button {
                    isSubmitting = true
                    replyText = nil
                    let photo = pendingPhoto
                    Task {
                        let res = await api.submitChoreReasoning(chore: chore, message: noteText, image: photo)
                        isSubmitting = false
                        if res.passed {
                            onDismiss()
                        } else {
                            replyText = res.reply
                        }
                    }
                } label: {
                    HStack {
                        if isSubmitting { ProgressView().tint(.white) }
                        Text("Submit to Gemini")
                            .font(.subheadline.bold())
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(PaperTheme.terracotta)
                .disabled(isSubmitting || (noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && pendingPhoto == nil))
            }
            .padding(18)
            .liquidGlassCard(cornerRadius: 24)
            .padding(.horizontal, 18)
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker(sourceType: .camera) { img in
                pendingPhoto = img
            }
            .ignoresSafeArea()
        }
    }
}

struct SharedListCardModel: Identifiable {
    let id: String
    let title: String
    let subtitle: String?
    let isCombined: Bool
    let groupName: String?
    let sourceLists: [ShoppingList]
    var allItems: [ShoppingItem] {
        sourceLists.flatMap(\.items)
    }
}

struct LocalValue08XTab: View {
    @ObservedObject var api: APIClient
    let onOpenSettings: () -> Void
    @State private var newTaskTitle = ""
    @State private var isUrgent = false
    @State private var editingTask: LocalValue08XTask? = nil
    @State private var editTitle = ""
    @State private var editNotes = ""
    @State private var editUrgent = false
    @State private var listViewMode: String = "combined" // combined | separate
    @State private var showNewListAlert = false
    @State private var newListName = ""
    @State private var selectedCardId: String? = nil
    @State private var dismissedSuggestions: Set<String> = []
    @State private var askContext: AssistantContext? = nil

    private let cardColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
    ]

    private var listCards: [SharedListCardModel] {
        let lists = api.status?.shoppingLists ?? []
        if listViewMode == "separate" {
            return lists.map { lst in
                SharedListCardModel(
                    id: "list-\(lst.id)",
                    title: lst.name,
                    subtitle: (lst.canonicalStore ?? "").isEmpty ? nil : lst.canonicalStore,
                    isCombined: false,
                    groupName: nil,
                    sourceLists: [lst]
                )
            }
        }
        var cards: [SharedListCardModel] = []
        var grouped: [String: [ShoppingList]] = [:]
        var groupOrder: [String] = []
        for lst in lists {
            let grp = (lst.combinedGroup ?? "").trimmingCharacters(in: .whitespaces)
            if !grp.isEmpty {
                if grouped[grp] == nil { groupOrder.append(grp) }
                grouped[grp, default: []].append(lst)
            } else {
                cards.append(SharedListCardModel(
                    id: "list-\(lst.id)",
                    title: lst.name,
                    subtitle: (lst.canonicalStore ?? "").isEmpty ? nil : lst.canonicalStore,
                    isCombined: false,
                    groupName: nil,
                    sourceLists: [lst]
                ))
            }
        }
        for grp in groupOrder {
            let srcs = grouped[grp] ?? []
            let sub = srcs.map(\.name).joined(separator: " + ")
            cards.insert(SharedListCardModel(
                id: "group-\(grp)",
                title: grp,
                subtitle: sub,
                isCombined: true,
                groupName: grp,
                sourceLists: srcs
            ), at: 0)
        }
        return cards
    }

    var body: some View {
        NavigationStack {
            ZStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        // Fuzzy same-category combine suggestions (e.g., H-E-B + Kroger, Lowe's + Home Depot)
                        let suggestions = (api.status?.combineSuggestions ?? []).filter { !dismissedSuggestions.contains($0.id) }
                        ForEach(suggestions) { sug in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 8) {
                                    Image(systemName: "arrow.triangle.merge")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(PaperTheme.accent)
                                    Text("Combine similar lists?")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(PaperTheme.ink)
                                }
                                Text(sug.prompt)
                                    .font(.caption)
                                    .foregroundColor(PaperTheme.muted)
                                HStack(spacing: 8) {
                                    Button("Combine") {
                                        Task { await api.combineShoppingLists(listIds: sug.listIds, groupName: sug.groupName) }
                                    }
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(PaperTheme.accentFill)
                                    .foregroundColor(PaperTheme.accentInk)
                                    .cornerRadius(9)
                                    .buttonStyle(.plain)

                                    Button("Keep Separate") {
                                        dismissedSuggestions.insert(sug.id)
                                    }
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(PaperTheme.elevated)
                                    .foregroundColor(PaperTheme.ink)
                                    .cornerRadius(9)
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .liquidGlassCard(cornerRadius: 16)
                        }

                        // Card-Based Shared Lists Grid
                        HStack {
                            Text("Lists")
                                .font(.caption.weight(.semibold))
                                .textCase(.uppercase)
                                .foregroundColor(.white)
                            Spacer()
                            HStack(spacing: 4) {
                                ForEach([("combined", "Combined"), ("separate", "By Store")], id: \.0) { key, label in
                                    Button {
                                        withAnimation(.easeOut(duration: 0.15)) { listViewMode = key }
                                    } label: {
                                        Text(label)
                                            .font(.caption2.weight(.semibold))
                                            .foregroundColor(listViewMode == key ? PaperTheme.Stock.gold.ink : PaperTheme.ink)
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 4)
                                            .background(listViewMode == key ? PaperTheme.Stock.gold.tile : PaperTheme.card)
                                            .clipShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(PaperTheme.Stock.plum.tile, in: RoundedRectangle(cornerRadius: 12))

                        LazyVGrid(columns: cardColumns, spacing: 10) {
                            ForEach(listCards) { card in
                                let openItems = card.allItems.filter { !$0.checked }
                                Button {
                                    selectedCardId = card.id
                                } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack {
                                            Text(card.title)
                                                .font(.subheadline.weight(.bold))
                                                .foregroundColor(.white)
                                                .lineLimit(1)
                                            Spacer()
                                            Text("\(openItems.count)")
                                                .font(.caption.weight(.bold))
                                                .monospacedDigit()
                                                .foregroundColor(.white.opacity(0.92))
                                        }
                                        if let sub = card.subtitle, !sub.isEmpty {
                                            Text(sub)
                                                .font(.caption2.weight(.semibold))
                                                .foregroundColor(.white)
                                                .padding(.horizontal, 7)
                                                .padding(.vertical, 2)
                                                .background(.white.opacity(0.16))
                                                .clipShape(Capsule())
                                                .lineLimit(1)
                                        }
                                        VStack(alignment: .leading, spacing: 3) {
                                            if openItems.isEmpty {
                                                Text("No open items")
                                                    .font(.caption)
                                                    .foregroundColor(.white.opacity(0.85))
                                            } else {
                                                ForEach(openItems.prefix(3)) { it in
                                                    Text(card.isCombined ? "\(it.name) · \(it.originStore ?? "")" : it.name)
                                                        .font(.caption)
                                                        .foregroundColor(.white.opacity(0.92))
                                                        .lineLimit(1)
                                                }
                                            }
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(13)
                                    .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
                                    .background(card.isCombined ? PaperTheme.Stock.teal.tile : PaperTheme.Stock.clay.tile,
                                                in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }

                            // + New List rounded card
                            Button {
                                newListName = ""
                                showNewListAlert = true
                            } label: {
                                VStack(spacing: 6) {
                                    Image(systemName: "plus")
                                        .font(.title3.weight(.semibold))
                                        .foregroundColor(PaperTheme.accent)
                                    Text("New List")
                                        .font(.caption.weight(.semibold))
                                        .foregroundColor(PaperTheme.muted)
                                }
                                .frame(maxWidth: .infinity, minHeight: 118)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(PaperTheme.muted, style: StrokeStyle(lineWidth: 1.2, dash: [5]))
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        // Shared Household Tasks section
                        Text("Household Tasks")
                            .font(.caption.weight(.semibold))
                            .textCase(.uppercase)
                            .foregroundColor(.white)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(PaperTheme.Stock.teal.tile, in: RoundedRectangle(cornerRadius: 12))

                        HStack(spacing: 8) {
                            TextField("Add shared task or errand...", text: $newTaskTitle)
                                .textFieldStyle(.plain)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(PaperTheme.card)
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(PaperTheme.cardBorder))
                                .cornerRadius(12)
                                .onSubmit { submitTask() }

                            Button {
                                isUrgent.toggle()
                            } label: {
                                Image(systemName: "flame.fill")
                                    .foregroundColor(isUrgent ? PaperTheme.crimson : PaperTheme.muted)
                                    .padding(10)
                                    .background(isUrgent ? PaperTheme.crimson.opacity(0.16) : PaperTheme.card)
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(isUrgent ? PaperTheme.crimson : PaperTheme.cardBorder))
                                    .cornerRadius(12)
                            }
                            .buttonStyle(.plain)

                            Button {
                                submitTask()
                            } label: {
                                Image(systemName: "plus")
                                    .font(.headline.bold())
                                    .foregroundColor(PaperTheme.accentInk)
                                    .frame(width: 40, height: 40)
                                    .background(PaperTheme.accentFill)
                                    .cornerRadius(12)
                            }
                            .buttonStyle(.plain)
                        }

                        let tasks = api.status?.LocalValue09XTasks ?? []
                        if tasks.isEmpty {
                            VStack(spacing: 8) {
                                Image(systemName: "person.2")
                                    .font(.system(size: 32))
                                    .foregroundColor(PaperTheme.muted.opacity(0.7))
                                Text("No shared tasks yet")
                                    .font(.subheadline.bold())
                                    .foregroundColor(PaperTheme.ink)
                                Text("Add household errands or tasks above — synced live with LocalValue08X.")
                                    .font(.caption)
                                    .foregroundColor(PaperTheme.muted)
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 36)
                        } else {
                            VStack(spacing: 10) {
                                ForEach(tasks) { task in
                                    HStack(spacing: 12) {
                                        Image(systemName: task.done ? "checkmark.circle.fill" : "circle")
                                            .font(.title3)
                                            .foregroundColor(task.done ? PaperTheme.sage : (task.isUrgent ? PaperTheme.crimson : PaperTheme.muted))
                                        VStack(alignment: .leading, spacing: 2) {
                                            HStack(spacing: 5) {
                                                if task.isUrgent {
                                                    Image(systemName: "flame.fill")
                                                        .font(.caption.weight(.semibold))
                                                        .foregroundColor(PaperTheme.crimson)
                                                }
                                                Text(task.title)
                                                    .font(.subheadline.bold())
                                                    .strikethrough(task.done)
                                                    .foregroundColor(task.done ? PaperTheme.muted : PaperTheme.ink)
                                            }
                                            Text(task.notes.isEmpty ? "From \(task.addedBy)" : task.notes)
                                                .font(.caption)
                                                .foregroundColor(PaperTheme.muted)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                        PrecisionOverflowMenu(title: task.title) {
                                            sharedTaskMenuItems(for: task)
                                        }
                                    }
                                    .padding(14)
                                    .liquidGlassCard(cornerRadius: 16)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        Task { await api.toggleLocalValue08XTask(task) }
                                    }
                                    .contextMenu { sharedTaskMenuItems(for: task) }
                                }
                            }
                        }
                    }
                    .padding()
                }
            }
            .pagePaper(.plum)
            .navigationTitle("Shared")
            .alert("New Shared List", isPresented: $showNewListAlert) {
                TextField("e.g. H-E-B, Kroger, Home Depot", text: $newListName)
                Button("Create") {
                    let name = newListName.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty else { return }
                    Task { await api.createShoppingList(name: name, autoClear: false) }
                }
                Button("Cancel", role: .cancel) {}
            }
            .sheet(isPresented: Binding(
                get: { selectedCardId != nil },
                set: { if !$0 { selectedCardId = nil } }
            )) {
                if let cid = selectedCardId, let card = listCards.first(where: { $0.id == cid }) {
                    SharedListDetailSheet(api: api, card: card, onDismiss: { selectedCardId = nil })
                }
            }
            .sheet(item: $editingTask) { task in
                NavigationStack {
                    Form {
                        Section("Task") {
                            TextField("Title", text: $editTitle)
                            TextField("Notes", text: $editNotes, axis: .vertical)
                                .lineLimit(2...4)
                            Toggle("Urgent", isOn: $editUrgent)
                        }
                    }
                    .navigationTitle("Edit")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { editingTask = nil }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") {
                                let t = editTitle
                                let n = editNotes
                                let u = editUrgent
                                editingTask = nil
                                Task { await api.updateLocalValue08XTask(task, title: t, notes: n, dueDate: task.dueDate, isUrgent: u) }
                            }
                            .disabled(editTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                }
                .presentationDetents([.medium])
            }
            .sheet(item: $askContext) { ctx in
                AskChoreLockSheet(api: api, context: ctx)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text(DateLabelHelper.todayShort)
                        .font(.subheadline.bold())
                        .foregroundColor(PaperTheme.terracotta)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    LiquidGlassCircleButton(systemName: "wand.and.stars") {
                        askContext = AssistantContext(kind: "global", itemId: nil, label: "")
                    }
                    LiquidGlassCircleButton(systemName: "gearshape.fill", action: onOpenSettings)
                }
            }
            .refreshable { await api.refresh() }
        }
    }

    @ViewBuilder
    private func sharedTaskMenuItems(for task: LocalValue08XTask) -> some View {
        if task.done {
            Button { Task { await api.duplicateLocalValue08XTask(task) } } label: {
                Label("Duplicate", systemImage: "plus.square.on.square")
            }
            Divider()
            Button(role: .destructive) {
                withAnimation(.easeOut(duration: 0.18)) {
                    api.deleteLocalValue08XTaskWithUndo(task)
                }
            } label: {
                Label("Delete", systemImage: "trash")
            }
        } else {
            Button {
                editTitle = task.title
                editNotes = task.notes
                editUrgent = task.isUrgent
                editingTask = task
            } label: {
                Label("Edit…", systemImage: "pencil")
            }
            Button { Task { await api.flagLocalValue08XTask(task) } } label: {
                Label(task.isUrgent ? "Clear Urgent" : "Urgent", systemImage: "flame.fill")
            }
            Button { Task { await api.duplicateLocalValue08XTask(task) } } label: {
                Label("Duplicate", systemImage: "plus.square.on.square")
            }
            Divider()
            Button(role: .destructive) {
                withAnimation(.easeOut(duration: 0.18)) {
                    api.deleteLocalValue08XTaskWithUndo(task)
                }
            } label: {
                Label("Delete", systemImage: "trash")
            }
            Divider()
            Button {
                askContext = AssistantContext(kind: "shared_task", itemId: task.id, label: task.title)
            } label: {
                Label("Ask ChoreLock…", systemImage: "wand.and.stars")
            }
        }
    }

    private func submitTask() {
        let trimmed = newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let urgent = isUrgent
        newTaskTitle = ""
        isUrgent = false
        Task { await api.addLocalValue08XTask(title: trimmed, isUrgent: urgent) }
    }
}

struct SharedListDetailSheet: View {
    @ObservedObject var api: APIClient
    let card: SharedListCardModel
    let onDismiss: () -> Void
    @State private var newItemName = ""
    @State private var targetListId: Int = 0
    @State private var editingItem: ShoppingItem? = nil
    @State private var convertingItem: ShoppingItem? = nil
    @State private var newListPromptItem: ShoppingItem? = nil
    @State private var newListPromptCopyMode: Bool = false
    @State private var newListPromptName: String = ""
    @State private var askContext: AssistantContext? = nil
    @State private var inStoreMode = false
    @State private var showChecked = false

    private var activeLists: [ShoppingList] {
        api.status?.shoppingLists ?? []
    }

    private var liveSourceLists: [ShoppingList] {
        let ids = Set(card.sourceLists.map(\.id))
        return activeLists.filter { ids.contains($0.id) }
    }

    private var liveItems: [ShoppingItem] {
        liveSourceLists.flatMap(\.items)
    }

    private var uncheckedItems: [ShoppingItem] {
        liveItems.filter { !$0.checked }
    }

    private var checkedItems: [ShoppingItem] {
        liveItems.filter { $0.checked }
    }

    private var groupedByAisle: [(String, [ShoppingItem])] {
        let dict = Dictionary(grouping: uncheckedItems) { ($0.aisle ?? "").isEmpty ? "General" : ($0.aisle ?? "General") }
        return dict.keys.sorted().map { ($0, dict[$0] ?? []) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                LiquidGlassBackdrop()
                ScrollView {
                    VStack(spacing: 12) {
                        HStack(spacing: 8) {
                            TextField("Add item...", text: $newItemName)
                                .textFieldStyle(.plain)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(PaperTheme.card)
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(PaperTheme.cardBorder))
                                .cornerRadius(12)
                                .onSubmit { addItem() }

                            Button { addItem() } label: {
                                Image(systemName: "plus")
                                    .font(.headline.bold())
                                    .foregroundColor(PaperTheme.accentInk)
                                    .frame(width: 40, height: 40)
                                    .background(PaperTheme.accentFill)
                                    .cornerRadius(12)
                            }
                            .buttonStyle(.plain)
                        }

                        // In-Store Mode & Clear Done strip
                        HStack(spacing: 8) {
                            Button {
                                inStoreMode.toggle()
                                UIApplication.shared.isIdleTimerDisabled = inStoreMode
                            } label: {
                                Label(inStoreMode ? "In-Store On" : "In-Store Mode", systemImage: inStoreMode ? "cart.fill" : "cart")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(inStoreMode ? PaperTheme.accentFill : PaperTheme.elevated)
                                    .foregroundColor(inStoreMode ? PaperTheme.accentInk : PaperTheme.ink)
                                    .cornerRadius(14)
                            }
                            .buttonStyle(.plain)

                            Spacer()

                            if !checkedItems.isEmpty {
                                Button("Clear Checked (\(checkedItems.count))") {
                                    Task {
                                        for sl in liveSourceLists {
                                            await api.clearCheckedShoppingItems(listId: sl.id)
                                        }
                                    }
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundColor(PaperTheme.crimson)
                                .buttonStyle(.plain)
                            }
                        }

                        if let staples = api.status?.shoppingStaples, !staples.isEmpty {
                            ShoppingStaplesBar(staples: staples) { st in
                                let lid = targetListId != 0 ? targetListId : (liveSourceLists.first?.id ?? 1)
                                Task {
                                    await api.addShoppingItemRich(
                                        listId: lid,
                                        name: st.name,
                                        category: st.category ?? "food",
                                        aisle: st.aisle ?? "",
                                        quantity: st.quantity ?? "",
                                        storeHint: st.storeHint ?? ""
                                    )
                                }
                            }
                        }

                        if card.isCombined && liveSourceLists.count > 1 {
                            HStack(spacing: 6) {
                                Text("Add to:")
                                    .font(.caption)
                                    .foregroundColor(PaperTheme.muted)
                                ForEach(liveSourceLists) { sl in
                                    let sel = (targetListId == 0 ? liveSourceLists.first?.id : targetListId) == sl.id
                                    Button(sl.name) { targetListId = sl.id }
                                        .font(.caption2.weight(.semibold))
                                        .foregroundColor(sel ? PaperTheme.accentInk : PaperTheme.muted)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(sel ? PaperTheme.accentFill : PaperTheme.card)
                                        .clipShape(Capsule())
                                        .buttonStyle(.plain)
                                }
                                Spacer()
                            }
                        }

                        if liveItems.isEmpty {
                            Text("No items yet.")
                                .font(.subheadline)
                                .foregroundColor(PaperTheme.muted)
                                .padding(.vertical, 32)
                        } else {
                            if inStoreMode {
                                ForEach(groupedByAisle, id: \.0) { aisleName, group in
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(aisleName.uppercased())
                                            .font(.caption2.weight(.bold))
                                            .foregroundColor(PaperTheme.accent)
                                            .padding(.leading, 4)
                                        ForEach(group) { item in
                                            sharedUnifiedRow(item)
                                        }
                                    }
                                }
                            } else {
                                VStack(spacing: 8) {
                                    ForEach(uncheckedItems) { item in
                                        sharedUnifiedRow(item)
                                    }
                                }
                            }

                            if !checkedItems.isEmpty {
                                DisclosureGroup(isExpanded: $showChecked) {
                                    VStack(spacing: 8) {
                                        ForEach(checkedItems) { item in
                                            sharedUnifiedRow(item)
                                        }
                                    }
                                    .padding(.top, 6)
                                } label: {
                                    Text("Checked (\(checkedItems.count))")
                                        .font(.caption.weight(.bold))
                                        .foregroundColor(PaperTheme.muted)
                                }
                                .padding(12)
                                .background(PaperTheme.card.opacity(0.65))
                                .cornerRadius(14)
                            }
                        }
                    }
                    .padding()
                }
            }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
            .sheet(item: $editingItem) { item in
                ShoppingItemEditorSheet(api: api, item: item)
            }
            .sheet(item: $convertingItem) { item in
                ConvertShoppingItemSheet(api: api, item: item)
            }
            .sheet(item: $askContext) { ctx in
                AskChoreLockSheet(api: api, context: ctx)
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
            .navigationTitle(card.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if card.isCombined, let grp = card.groupName {
                        Button("Separate Lists") {
                            Task {
                                await api.uncombineShoppingLists(groupName: grp)
                                onDismiss()
                            }
                        }
                        .font(.subheadline)
                        .foregroundColor(PaperTheme.amber)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { onDismiss() }
                }
            }
        }
    }

    private func sharedUnifiedRow(_ item: ShoppingItem) -> some View {
        UnifiedShoppingItemRow(
            item: item,
            activeLists: activeLists,
            showStoreBadge: card.isCombined,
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
            }
        )
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .liquidGlassCard(cornerRadius: 14)
    }

    private func addItem() {
        let trimmed = newItemName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let lid = targetListId != 0 ? targetListId : (liveSourceLists.first?.id ?? 1)
        newItemName = ""
        Task { await api.addShoppingItem(listId: lid, name: trimmed) }
    }
}

enum DateLabelHelper {
    static var todayShort: String {
        let f = DateFormatter()
        f.dateFormat = "EEE, MMM d"
        return f.string(from: Date())
    }

    static func prettyDate(iso: String) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        guard let d = f.date(from: String(iso.prefix(10))) else { return iso }
        let out = DateFormatter()
        out.dateFormat = "EEE, MMM d"
        return out.string(from: d)
    }

    static func scheduledSubtitle(iso: String, todayIso: String, prefix: String = "Scheduled on") -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        guard let d1 = f.date(from: String(iso.prefix(10))) else { return "\(prefix) \(iso)" }
        let d2 = f.date(from: String(todayIso.prefix(10))) ?? Date()
        let diff = Calendar.current.dateComponents([.day], from: d1, to: d2).day ?? 0
        let rel: String
        if diff >= 0 {
            rel = "\(diff) \(diff == 1 ? "day" : "days") ago"
        } else {
            let ahead = -diff
            rel = "in \(ahead) \(ahead == 1 ? "day" : "days")"
        }
        return "\(prefix) \(prettyDate(iso: iso)) (\(rel))"
    }
}

struct PacingCountdownView: View {
    let deadlineISO: String
    let slotMinutes: Int
    let stage: Int

    private static func parseLocalISO(_ str: String) -> Date? {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f.date(from: String(str.prefix(19)))
    }

    private static func formatSeconds(_ totalSec: Int) -> String {
        let s = abs(totalSec)
        let h = s / 3600
        let m = (s % 3600) / 60
        let sec = s % 60
        if h > 0 {
            return String(format: "%dh %02dm %02ds", h, m, sec)
        }
        return String(format: "%02d:%02d", m, sec)
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            if let deadline = PacingCountdownView.parseLocalISO(deadlineISO) {
                let remainingSec = Int(deadline.timeIntervalSince(context.date))
                let isOverdue = remainingSec < 0
                HStack(spacing: 8) {
                    Image(systemName: isOverdue ? "exclamationmark.triangle.fill" : "timer")
                        .font(.subheadline.bold())
                        .foregroundColor(isOverdue || stage >= 3 ? PaperTheme.crimson : PaperTheme.terracotta)
                    Text(isOverdue
                         ? "Overdue +\(PacingCountdownView.formatSeconds(remainingSec))"
                         : "Next chore in \(PacingCountdownView.formatSeconds(remainingSec))")
                        .font(.subheadline.bold().monospacedDigit())
                        .foregroundColor(isOverdue || stage >= 3 ? PaperTheme.crimson : PaperTheme.ink)
                    Spacer()
                    if slotMinutes > 0 {
                        Text("\(slotMinutes)m/chore")
                            .font(.caption.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(PaperTheme.sage.opacity(0.15))
                            .foregroundColor(PaperTheme.sage)
                            .cornerRadius(8)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(isOverdue || stage >= 3 ? PaperTheme.crimson.opacity(0.10) : PaperTheme.canvas)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(isOverdue || stage >= 3 ? PaperTheme.crimson.opacity(0.45) : PaperTheme.cardBorder)
                )
                .cornerRadius(10)
            }
        }
    }
}

struct TimedAfterPhotoButton: View {
    let chore: Chore
    @ObservedObject var api: APIClient
    let onPhotoTap: (Chore, Bool) -> Void

    private static func parseLocalISO(_ str: String) -> Date? {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f.date(from: String(str.prefix(19)))
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            let minGap = chore.minPhotoGapSeconds ?? 60
            let maxGap = chore.maxPhotoGapSeconds ?? 0
            let taken = (chore.beforeTakenAt ?? "").isEmpty ? nil : TimedAfterPhotoButton.parseLocalISO(chore.beforeTakenAt ?? "")
            let elapsed = taken.map { Int(context.date.timeIntervalSince($0)) } ?? minGap

            if maxGap > 0 && elapsed > maxGap {
                Button {
                    api.infoBanner = "Window expired (over \(maxGap / 60)m). Take a fresh before photo."
                    onPhotoTap(chore, true)
                } label: {
                    Label("Before Photo", systemImage: "camera.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(PaperTheme.terracotta)
                .controlSize(.small)
            } else if elapsed < minGap {
                let left = max(1, minGap - elapsed)
                let lbl = String(format: "%d:%02d", left / 60, left % 60)
                Button("After Photo · \(lbl)") {
                    api.infoBanner = "Wait \(lbl) for after photo (or hold to submit early)."
                }
                .buttonStyle(.borderedProminent)
                .tint(PaperTheme.muted)
                .controlSize(.small)
            } else {
                Button {
                    onPhotoTap(chore, false)
                } label: {
                    Label("After Photo", systemImage: "camera.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(PaperTheme.crimson)
                .controlSize(.small)
            }
        }
    }
}

struct DateModeToggle: View {
    @Binding var mode: String  // "start" or "due"

    var body: some View {
        HStack(spacing: 4) {
            pill(id: "start", title: "Start on", icon: "play.circle.fill")
            pill(id: "due", title: "Due by", icon: "flag.checkered")
        }
        .padding(3)
        .background(PaperTheme.card)
        .overlay(Capsule().stroke(PaperTheme.cardBorder))
        .clipShape(Capsule())
    }

    @ViewBuilder
    private func pill(id: String, title: String, icon: String) -> some View {
        let sel = mode == id
        Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                mode = id
            }
        } label: {
            Label(title, systemImage: icon)
                .font(.caption.bold())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(sel ? PaperTheme.terracotta : Color.clear)
                .foregroundColor(sel ? .white : PaperTheme.muted)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct MaintenancePromptPopout: View {
    let count: Int
    let onScheduleNow: () -> Void
    let onLater: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.42)
                .ignoresSafeArea()
                .onTapGesture { onLater() }

            VStack(spacing: 14) {
                Image(systemName: "wrench.and.screwdriver.fill")
                    .font(.system(size: 38))
                    .foregroundColor(PaperTheme.terracotta)
                Text("Schedule Maintenance Tasks")
                    .font(.title3.bold())
                    .foregroundColor(PaperTheme.ink)
                Text("Schedule recurring maintenance tasks so they sync to your calendar & reminders.")
                    .font(.subheadline)
                    .foregroundColor(PaperTheme.muted)
                    .multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    Button("Later") { onLater() }
                        .buttonStyle(.bordered)
                        .tint(PaperTheme.muted)
                        .frame(maxWidth: .infinity)
                    Button("Schedule Now") { onScheduleNow() }
                        .buttonStyle(.borderedProminent)
                        .tint(PaperTheme.sage)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(22)
            .liquidGlassCard(cornerRadius: 24)
            .padding(.horizontal, 24)
        }
    }
}

struct MaintenanceHubView: View {
    @ObservedObject var api: APIClient
    @State private var showAddSheet = false
    @State private var pickingChore: Chore?
    @State private var pickedDate = Date()

    private func maintenanceEffectiveDate(_ chore: Chore) -> String {
        (chore.scheduledDate ?? "").isEmpty ? (chore.nextDueDate ?? "") : (chore.scheduledDate ?? "")
    }

    private func daysFromToday(_ iso: String) -> Int? {
        let trimmed = iso.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let fmt = DateFormatter()
        fmt.calendar = Calendar.current
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        guard let date = fmt.date(from: String(trimmed.prefix(10))) else { return nil }
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        return cal.dateComponents([.day], from: start, to: cal.startOfDay(for: date)).day
    }

    private func cadenceLabel(for chore: Chore) -> String {
        switch (chore.section ?? "").lowercased() {
        case "monthly": return "Monthly"
        case "quarterly": return "3m"
        case "semiannual": return "6m"
        case "annual": return "12m"
        default: return "Every \(chore.intervalDays)d"
        }
    }

    private func maintenanceRow(_ chore: Chore) -> some View {
        let date = maintenanceEffectiveDate(chore)
        let unscheduled = (chore.scheduledDate ?? "").isEmpty && (chore.lastCompletedDate ?? "").isEmpty
        let label = unscheduled || date.isEmpty ? "Pick date" : DateLabelHelper.prettyDate(iso: date)
        return HStack(spacing: 8) {
            PrecisionCheckbox(checked: chore.completedToday, accessibilityText: "Toggle \(chore.title)") {
                Task {
                    if chore.completedToday { await api.uncompleteChore(chore) }
                    else { await api.completeChore(chore) }
                }
            }
            .disabled(chore.requirePhoto && !chore.completedToday)
            Button {
                let formatter = DateFormatter()
                formatter.dateFormat = "yyyy-MM-dd"
                pickedDate = formatter.date(from: String(date.prefix(10))) ?? Date()
                pickingChore = chore
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(chore.title).font(PrecisionType.rowTitle)
                        Text("\(cadenceLabel(for: chore)) · \(label)".uppercased())
                            .font(PrecisionType.monoSmall).foregroundStyle(PaperTheme.muted)
                    }
                    Spacer()
                    Image(systemName: "calendar").foregroundStyle(PaperTheme.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 6).padding(.trailing, 16).padding(.vertical, 10)
        .precisionBand()
    }

    @ViewBuilder
    private func maintenanceSection(_ title: String, chores: [Chore]) -> some View {
        if !chores.isEmpty {
            PrecisionSectionHeading(title: title, count: chores.count)
            ForEach(chores) { chore in maintenanceRow(chore) }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                let allMaint = (api.status?.chores ?? []).filter(\.isMaintenance)
                let toSchedule = allMaint.filter { ($0.scheduledDate ?? "").isEmpty && ($0.lastCompletedDate ?? "").isEmpty }
                let remaining = allMaint.filter { !(($0.scheduledDate ?? "").isEmpty && ($0.lastCompletedDate ?? "").isEmpty) }
                let due = remaining.filter { chore in
                    guard let days = daysFromToday(maintenanceEffectiveDate(chore)) else { return true }
                    return days <= 7
                }.sorted { maintenanceEffectiveDate($0) < maintenanceEffectiveDate($1) }
                let upcoming = remaining.filter { chore in
                    guard let days = daysFromToday(maintenanceEffectiveDate(chore)) else { return false }
                    return days > 7
                }.sorted { maintenanceEffectiveDate($0) < maintenanceEffectiveDate($1) }

                if allMaint.isEmpty {
                    Text("No maintenance tasks yet. Tap + to add one.")
                        .font(.subheadline)
                        .foregroundColor(PaperTheme.muted)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 28)
                } else {
                    maintenanceSection("Due", chores: due)
                    maintenanceSection("Upcoming", chores: upcoming)
                    maintenanceSection("To Schedule", chores: toSchedule)
                }
            }
        }
        .destinationPaper(.maintenance)
        .navigationTitle("Maintenance")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showAddSheet = true
                } label: { Image(systemName: "plus") }
                .accessibilityLabel("Add maintenance")
            }
        }
        .sheet(isPresented: $showAddSheet) {
            AddMaintenanceSheet(api: api)
        }
        .sheet(item: $pickingChore) { chore in
            NavigationStack {
                VStack(spacing: 16) {
                    Text(chore.title)
                        .font(.headline)
                        .multilineTextAlignment(.center)
                    Text("Adds to Calendar & sets reminders 1 month, 1 week, and 2 days before.")
                        .font(.caption)
                        .foregroundColor(PaperTheme.muted)
                        .multilineTextAlignment(.center)
                    DatePicker("Scheduled Date", selection: $pickedDate, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .tint(PaperTheme.terracotta)
                    Button("Save Date") {
                        let c = chore
                        let d = pickedDate
                        pickingChore = nil
                        Task { await api.scheduleMaintenance(c, date: d) }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(PaperTheme.sage)
                    .frame(maxWidth: .infinity)
                    Spacer()
                }
                .padding()
                .navigationTitle("Schedule Task")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { pickingChore = nil }
                    }
                }
            }
        }
    }
}

struct MaintenanceCategoryView: View {
    @ObservedObject var api: APIClient
    let sectionKey: String
    let title: String
    @State private var pickingChore: Chore?
    @State private var pickedDate = Date()

    var body: some View {
        let items = (api.status?.chores ?? []).filter { $0.isMaintenance && ($0.section ?? "") == sectionKey }
        ScrollView {
            VStack(spacing: 12) {
                ForEach(items) { chore in
                    let sched = (chore.scheduledDate ?? "").isEmpty ? (chore.nextDueDate ?? "") : (chore.scheduledDate ?? "")
                    let isUnscheduled = (chore.scheduledDate ?? "").isEmpty && (chore.lastCompletedDate ?? "").isEmpty
                    Button {
                        let fmt = DateFormatter()
                        fmt.dateFormat = "yyyy-MM-dd"
                        pickedDate = fmt.date(from: String(sched.prefix(10))) ?? Date()
                        pickingChore = chore
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(chore.title)
                                    .font(.subheadline.bold())
                                    .foregroundColor(PaperTheme.ink)
                                if isUnscheduled {
                                    Text("Tap to pick date")
                                        .font(.caption)
                                        .foregroundColor(PaperTheme.terracotta)
                                } else if !sched.isEmpty {
                                    Text("Scheduled: \(DateLabelHelper.prettyDate(iso: sched))")
                                        .font(.caption)
                                        .foregroundColor(PaperTheme.sage)
                                }
                            }
                            Spacer()
                            Image(systemName: "calendar")
                                .font(.subheadline)
                                .foregroundColor(isUnscheduled ? PaperTheme.terracotta : PaperTheme.muted)
                        }
                        .padding(14)
                        .liquidGlassCard(cornerRadius: 16)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
        .background(LiquidGlassBackdrop())
        .navigationTitle(title)
        .sheet(item: $pickingChore) { chore in
            NavigationStack {
                VStack(spacing: 16) {
                    Text(chore.title)
                        .font(.headline)
                        .multilineTextAlignment(.center)
                    Text("Adds to Calendar & sets reminders 1 month, 1 week, and 2 days before.")
                        .font(.caption)
                        .foregroundColor(PaperTheme.muted)
                        .multilineTextAlignment(.center)
                    DatePicker("Scheduled Date", selection: $pickedDate, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .tint(PaperTheme.terracotta)
                    Button("Save Date") {
                        let c = chore
                        let d = pickedDate
                        pickingChore = nil
                        Task { await api.scheduleMaintenance(c, date: d) }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(PaperTheme.sage)
                    .frame(maxWidth: .infinity)
                    Spacer()
                }
                .padding()
                .navigationTitle("Schedule Task")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { pickingChore = nil }
                    }
                }
            }
        }
    }
}

struct AddMaintenanceSheet: View {
    @ObservedObject var api: APIClient
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var section = "monthly"
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section("Maintenance Task") {
                    TextField("e.g. Change AC filter, Flush water heater", text: $title)
                    Picker("Repeats", selection: $section) {
                        Text("Monthly (30d)").tag("monthly")
                        Text("Every 3 Months").tag("quarterly")
                        Text("Every 6 Months").tag("semiannual")
                        Text("Every 12 Months").tag("annual")
                    }
                    DatePicker("First Scheduled Date", selection: $date, displayedComponents: .date)
                }
                Section {
                    Text("Automatically adds to your Maintenance list, Shared Calendar, and schedules external reminders 1 month, 1 week, and 2 days before.")
                        .font(.caption)
                        .foregroundColor(PaperTheme.muted)
                }
            }
            .navigationTitle("New Maintenance")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let t = title
                        let s = section
                        let d = date
                        dismiss()
                        Task { await api.addMaintenanceChore(title: t, section: s, date: d) }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct Confirmation1Popout: View {
    let notice: Confirmation1Notice
    let onDismiss: () -> Void
    @State private var secondsLeft = 15

    var body: some View {
        ZStack {
            Color.black.opacity(0.4)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(spacing: 14) {
                Image(systemName: "timer.circle.fill")
                    .font(.system(size: 44))
                    .foregroundColor(PaperTheme.terracotta)

                Text("Before photo saved")
                    .font(.title3.bold())
                    .foregroundColor(PaperTheme.ink)

                Text("Ready for your after photo in \(notice.minMinutes) min.")
                    .font(.subheadline)
                    .foregroundColor(PaperTheme.ink)
                    .multilineTextAlignment(.center)

                if notice.maxMinutes > 0 {
                    Text("Complete within \(notice.minMinutes)–\(notice.maxMinutes) mins so it stays valid.")
                        .font(.caption)
                        .foregroundColor(PaperTheme.muted)
                        .multilineTextAlignment(.center)
                }

                Button("Close (\(secondsLeft)s)") {
                    onDismiss()
                }
                .buttonStyle(.borderedProminent)
                .tint(PaperTheme.sage)
                .frame(maxWidth: .infinity)
            }
            .padding(22)
            .background(PaperTheme.canvas)
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(PaperTheme.cardBorder))
            .cornerRadius(24)
            .shadow(color: Color.black.opacity(0.25), radius: 24, y: 12)
            .padding(.horizontal, 26)
        }
        .task {
            while secondsLeft > 0 && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                secondsLeft -= 1
            }
            if !Task.isCancelled { onDismiss() }
        }
    }
}

struct ChoreReminderPopout: View {
    @ObservedObject var api: APIClient
    let chore: Chore
    let onDismiss: () -> Void

    @State private var selectedDayOffset = 0
    @State private var customTime = Date().addingTimeInterval(3600)

    private struct DayOpt: Identifiable {
        let id: Int       // 0...6
        let weekday: String
        let dayNum: String
        let date: Date
    }

    private var dayOptions: [DayOpt] {
        let cal = Calendar.current
        let wdFmt = DateFormatter()
        wdFmt.dateFormat = "EEE"
        let numFmt = DateFormatter()
        numFmt.dateFormat = "d"
        return (0...6).compactMap { offset in
            guard let d = cal.date(byAdding: .day, value: offset, to: Date()) else { return nil }
            return DayOpt(id: offset, weekday: wdFmt.string(from: d), dayNum: numFmt.string(from: d), date: d)
        }
    }

    private func nextOccurrence(hour: Int) -> Date {
        let cal = Calendar.current
        let now = Date()
        var comps = cal.dateComponents([.year, .month, .day], from: now)
        comps.hour = hour
        comps.minute = 0
        comps.second = 0
        if let todayAt = cal.date(from: comps), todayAt > now {
            return todayAt
        }
        let tomorrow = cal.date(byAdding: .day, value: 1, to: now) ?? now
        var tComps = cal.dateComponents([.year, .month, .day], from: tomorrow)
        tComps.hour = hour
        tComps.minute = 0
        tComps.second = 0
        return cal.date(from: tComps) ?? now.addingTimeInterval(3600)
    }

    private func scheduleAndClose(_ fireDate: Date) {
        NotificationManager.shared.scheduleChoreReminder(choreId: chore.id, choreTitle: chore.title, fireDate: fireDate)
        let fmt = DateFormatter()
        fmt.dateFormat = "EEE, MMM d 'at' h:mm a"
        api.infoBanner = "Reminder set: \(fmt.string(from: fireDate))"
        onDismiss()
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Add Reminder")
                            .font(.title3.bold())
                            .foregroundColor(PaperTheme.ink)
                        Text(chore.title)
                            .font(.subheadline)
                            .foregroundColor(PaperTheme.muted)
                            .lineLimit(2)
                    }
                    Spacer()
                    Button { onDismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.caption.bold())
                            .foregroundColor(PaperTheme.muted)
                            .frame(width: 28, height: 28)
                            .background(PaperTheme.card)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(PaperTheme.cardBorder))
                    }
                    .buttonStyle(.plain)
                }

                // Quick presets: 1 hr, 2 hrs, 5 AM, 6 AM, 8 AM
                HStack(spacing: 6) {
                    presetBtn("1 hr") { scheduleAndClose(Date().addingTimeInterval(3600)) }
                    presetBtn("2 hrs") { scheduleAndClose(Date().addingTimeInterval(7200)) }
                    presetBtn("5 AM") { scheduleAndClose(nextOccurrence(hour: 5)) }
                    presetBtn("6 AM") { scheduleAndClose(nextOccurrence(hour: 6)) }
                    presetBtn("8 AM") { scheduleAndClose(nextOccurrence(hour: 8)) }
                }

                Divider()

                Text("Or pick day & time (up to 6 days out)")
                    .font(.caption.bold())
                    .foregroundColor(PaperTheme.muted)

                HStack(spacing: 5) {
                    ForEach(dayOptions) { opt in
                        let isSel = opt.id == selectedDayOffset
                        Button {
                            selectedDayOffset = opt.id
                        } label: {
                            VStack(spacing: 2) {
                                Text(opt.weekday)
                                    .font(.caption2.bold())
                                Text(opt.dayNum)
                                    .font(.caption.bold())
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(isSel ? PaperTheme.terracotta : PaperTheme.card)
                            .foregroundColor(isSel ? .white : PaperTheme.ink)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(isSel ? Color.clear : PaperTheme.cardBorder))
                            .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack {
                    Text("Time")
                        .font(.subheadline.bold())
                        .foregroundColor(PaperTheme.ink)
                    Spacer()
                    DatePicker("", selection: $customTime, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(PaperTheme.card)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(PaperTheme.cardBorder))
                .cornerRadius(12)

                Button {
                    let cal = Calendar.current
                    let baseDay = dayOptions.first(where: { $0.id == selectedDayOffset })?.date ?? Date()
                    let tComps = cal.dateComponents([.hour, .minute], from: customTime)
                    var merged = cal.dateComponents([.year, .month, .day], from: baseDay)
                    merged.hour = tComps.hour
                    merged.minute = tComps.minute
                    merged.second = 0
                    let target = cal.date(from: merged) ?? Date().addingTimeInterval(3600)
                    scheduleAndClose(target)
                } label: {
                    Text("Set Reminder")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                }
                .buttonStyle(.borderedProminent)
                .tint(PaperTheme.sage)
            }
            .padding(18)
            .background(PaperTheme.canvas)
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(PaperTheme.cardBorder))
            .cornerRadius(24)
            .shadow(color: Color.black.opacity(0.25), radius: 24, y: 12)
            .padding(.horizontal, 18)
        }
    }

    @ViewBuilder
    private func presetBtn(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.caption.bold())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(PaperTheme.card)
                .foregroundColor(PaperTheme.ink)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(PaperTheme.cardBorder))
                .cornerRadius(10)
        }
        .buttonStyle(.plain)
    }
}

struct ArrivalKitchenCheckPopout: View {
    @ObservedObject var api: APIClient
    @Binding var photos: [String: UIImage]
    let onSnap: (String) -> Void
    let onDismiss: () -> Void
    @State private var sink: String?
    @State private var dishwasher: String?
    @State private var note: String?
    @State private var saved = false

    private var check: KitchenCheckInfo? { api.status?.kitchenCheck }
    private var hasChanges: Bool {
        !photos.isEmpty || sink != nil || dishwasher != nil || note != nil
    }

    private func camera(_ kind: String, _ title: String) -> some View {
        HStack(spacing: 6) {
            if let photo = photos[kind] {
                Image(uiImage: photo).resizable().scaledToFill()
                    .frame(width: 48, height: 40).clipShape(RoundedRectangle(cornerRadius: 5))
                Button { photos[kind] = nil } label: {
                    Image(systemName: "xmark.circle.fill").padding(5)
                }.accessibilityLabel("Remove " + title + " photo")
            }
            Button {
                api.kitchenUploadError = nil
                onSnap(kind)
            } label: {
                Label(photos[kind] == nil ? title : "Retake", systemImage: "camera")
                    .font(.subheadline.weight(.semibold)).padding(.vertical, 8)
            }
        }
        .foregroundColor(PaperTheme.signalOrange)
        .buttonStyle(.plain)
    }

    private func section(_ title: String, kind: String, source: String?, selection: Binding<String?>,
                         current: String?, choices: [(String, String)]) -> some View {
        let pending = photos[kind] != nil || photos["wide"] != nil
        let chosen = selection.wrappedValue ?? (pending ? nil : current)
        let badge = pending ? "Attached" : (source == "mixed" ? "Photo + you" :
                    (source == "gemini" ? "Photo" : (source == "manual" ? "You" : "")))
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.subheadline.bold())
                Text(badge).font(.caption2).foregroundColor(PaperTheme.muted)
                Spacer()
                camera(kind, "Photo")
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: choices.count == 3 ? 3 : 2)) {
                ForEach(choices.indices, id: \.self) { index in
                    let choice = choices[index]
                    statePill(choice.1, selected: chosen == choice.0,
                              isPositive: ["empty", "running", "rinsed_waiting"].contains(choice.0)) {
                        selection.wrappedValue = choice.0
                        saved = false
                    }
                }
            }
        }
        .padding(10).background(PaperTheme.card).cornerRadius(6)
    }

    private func save() async {
        guard await api.updateKitchenCheck(photos: photos, sink: sink, dishwasher: dishwasher,
                                           explanation: note) else { return }
        if check?.bothVerifiedOk == true || api.isOffline {
            onDismiss()
        } else {
            photos.removeAll()
            sink = nil
            dishwasher = nil
            note = nil
            saved = true
        }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.60).ignoresSafeArea()
            VStack(spacing: 12) {
                HStack {
                    Text("Kitchen Check").font(.title3.bold())
                    Spacer()
                    Button(action: onDismiss) {
                        Image(systemName: "xmark").padding(10)
                    }.accessibilityLabel("Close")
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(saved ? ("Saved. " + (check?.nextPrompt ?? "")) :
                            "Add photos and tell us what’s happening. Your selections take priority.")
                            .font(.subheadline).foregroundColor(PaperTheme.muted)
                        camera("wide", "One photo of both")
                        section("Sink", kind: "sink", source: check?.sinkSource, selection: $sink,
                                current: check?.sinkState, choices: [
                                    ("empty", "Clean"), ("has_dishes", "Dirty"), ("rinsed_waiting", "Rinsed waiting")])
                        section("Dishwasher", kind: "dishwasher", source: check?.dishwasherSource,
                                selection: $dishwasher, current: check?.dishwasherState, choices: [
                                    ("empty", "Empty"), ("running", "Running"),
                                    ("needs_unloading", "Needs unloading"), ("needs_loading", "Needs loading")])
                        TextField("Explain what the photo misses (optional)", text: Binding(
                            get: { note ?? check?.explanation ?? "" },
                            set: { note = String($0.prefix(500)) }
                        ), axis: .vertical)
                        .lineLimit(2...5).textFieldStyle(.roundedBorder)
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                if let error = api.kitchenUploadError {
                    Text(error).font(.caption).foregroundColor(PaperTheme.signalOrange)
                }
                Button { Task { await save() } } label: {
                    Text(api.isCheckingKitchenPhoto ? "Saving…" : "Save Kitchen Check")
                        .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent).tint(PaperTheme.actionFill)
                .disabled(!hasChanges)
            }
            .disabled(api.isCheckingKitchenPhoto)
            .foregroundColor(PaperTheme.ink)
            .padding(16).frame(maxHeight: 650)
            .background(PaperTheme.canvas).cornerRadius(10).padding(18)
        }
    }

    @ViewBuilder
    private func statePill(_ label: String, selected: Bool, isPositive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(selected ? (isPositive ? PaperTheme.sage.opacity(0.22) : PaperTheme.signalOrange) : PaperTheme.elevated)
                .foregroundColor(selected ? (isPositive ? PaperTheme.sage : PaperTheme.accentInk) : PaperTheme.muted)
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(selected ? (isPositive ? PaperTheme.sage.opacity(0.6) : PaperTheme.signalOrange) : PaperTheme.hairline, lineWidth: 1))
                .cornerRadius(4)
        }
        .buttonStyle(.plain)
    }
}

struct ChoreNotePopout: View {
    @ObservedObject var api: APIClient
    let chore: Chore
    let onDismiss: () -> Void
    @State private var noteText: String = ""

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Chore Note")
                            .font(.title3.bold())
                            .foregroundColor(PaperTheme.ink)
                        Text(chore.title)
                            .font(.subheadline)
                            .foregroundColor(PaperTheme.muted)
                            .lineLimit(2)
                    }
                    Spacer()
                    Button { onDismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.caption.bold())
                            .foregroundColor(PaperTheme.muted)
                            .frame(width: 28, height: 28)
                            .background(PaperTheme.card)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(PaperTheme.cardBorder))
                    }
                    .buttonStyle(.plain)
                }

                Text("Visible to LocalValue08X until this chore is completed.")
                    .font(.caption)
                    .foregroundColor(PaperTheme.muted)

                TextField("e.g. Buying one at HEB today", text: $noteText, axis: .vertical)
                    .lineLimit(2...5)
                    .padding(12)
                    .background(PaperTheme.card)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(PaperTheme.cardBorder))
                    .cornerRadius(12)

                HStack(spacing: 10) {
                    if !(chore.note ?? "").isEmpty {
                        Button("Clear") {
                            Task {
                                await api.saveChoreNote(chore, note: "")
                                onDismiss()
                            }
                        }
                        .buttonStyle(.bordered)
                        .tint(PaperTheme.crimson)
                    }
                    Spacer()
                    Button("Save Note") {
                        Task {
                            await api.saveChoreNote(chore, note: noteText)
                            onDismiss()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(PaperTheme.sage)
                }
            }
            .padding(18)
            .background(PaperTheme.canvas)
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(PaperTheme.cardBorder))
            .cornerRadius(24)
            .shadow(color: Color.black.opacity(0.25), radius: 24, y: 12)
            .padding(.horizontal, 18)
        }
        .onAppear {
            noteText = chore.note ?? ""
        }
    }
}

struct PassCelebrationOverlay: View {
    let celebration: PassCelebration
    let onDone: () -> Void
    @State private var popped = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.22)
                .ignoresSafeArea()
                .onTapGesture { onDone() }

            VStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(PaperTheme.sage.opacity(0.18))
                        .frame(width: 84, height: 84)
                        .scaleEffect(popped ? 1.0 : 0.6)
                    Circle()
                        .fill(PaperTheme.sage)
                        .frame(width: 64, height: 64)
                        .scaleEffect(popped ? 1.0 : 0.4)
                    Image(systemName: "checkmark")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundColor(.white)
                        .scaleEffect(popped ? 1.0 : 0.2)
                }
                Text(celebration.choreTitle)
                    .font(.headline)
                    .foregroundColor(PaperTheme.ink)
                    .multilineTextAlignment(.center)
                Text(celebration.message)
                    .font(.subheadline)
                    .foregroundColor(PaperTheme.muted)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 24)
            .background(PaperTheme.card)
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(PaperTheme.cardBorder))
            .cornerRadius(24)
            .shadow(color: Color.black.opacity(0.22), radius: 22, y: 10)
            .padding(.horizontal, 40)
        }
        .onAppear {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.65)) {
                popped = true
            }
            Task {
                try? await Task.sleep(nanoseconds: 1_350_000_000)
                onDone()
            }
        }
    }
}

struct TriagePopout: View {
    @ObservedObject var api: APIClient
    let chores: [Chore]
    let onDismiss: () -> Void
    @State private var selectedDays: [Int: Int] = [:]
    @State private var dateModes: [Int: String] = [:]
    @State private var requirePhotos: [Int: Bool] = [:]

    private static let dayShort = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    private static func nextDate(for weekday: Int) -> (iso: String, label: String) {
        let todayIdx = ChoresTab.todayWeekdayIndex()
        let delta = (weekday - todayIdx + 7) % 7
        let target = Calendar.current.date(byAdding: .day, value: delta, to: Date()) ?? Date()
        let isoFmt = DateFormatter()
        isoFmt.dateFormat = "yyyy-MM-dd"
        let lblFmt = DateFormatter()
        lblFmt.dateFormat = "EEE, MMM d"
        return (isoFmt.string(from: target), lblFmt.string(from: target))
    }

    var body: some View {
        let todayIdx = ChoresTab.todayWeekdayIndex()
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Assign Chore")
                        .font(.title3.bold())
                        .foregroundColor(PaperTheme.ink)
                    Spacer()
                    Button {
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption.bold())
                            .foregroundColor(PaperTheme.muted)
                            .frame(width: 28, height: 28)
                            .background(PaperTheme.card)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(PaperTheme.cardBorder))
                    }
                    .buttonStyle(.plain)
                }

                if chores.count > 2 {
                    ScrollView {
                        choreCards(todayIdx: todayIdx)
                    }
                    .frame(maxHeight: 420)
                } else {
                    choreCards(todayIdx: todayIdx)
                }
            }
            .padding(18)
            .liquidGlassCard(cornerRadius: 24)
            .padding(.horizontal, 18)
        }
    }

    @ViewBuilder
    private func choreCards(todayIdx: Int) -> some View {
        VStack(spacing: 12) {
            ForEach(chores) { chore in
                let selDay = selectedDays[chore.id] ?? todayIdx
                let selMode = dateModes[chore.id] ?? "start"
                let reqPhoto = requirePhotos[chore.id] ?? false
                let target = TriagePopout.nextDate(for: selDay)
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        if chore.isUrgent == true {
                            Image(systemName: "exclamationmark.circle.fill")
                                .foregroundColor(PaperTheme.crimson)
                        }
                        Text(chore.title)
                            .font(.headline)
                            .foregroundColor(PaperTheme.ink)
                    }

                    DateModeToggle(mode: Binding(
                        get: { dateModes[chore.id] ?? "start" },
                        set: { dateModes[chore.id] = $0 }
                    ))

                    HStack(spacing: 5) {
                        ForEach(0..<7, id: \.self) { idx in
                            let isSel = selDay == idx
                            let isToday = idx == todayIdx
                            Button {
                                selectedDays[chore.id] = idx
                            } label: {
                                VStack(spacing: 3) {
                                    Text(TriagePopout.dayShort[idx])
                                        .font(.caption2.bold())
                                    Circle()
                                        .fill(isToday ? (isSel ? Color.white : PaperTheme.terracotta) : Color.clear)
                                        .frame(width: 4, height: 4)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background(isSel ? PaperTheme.terracotta : PaperTheme.canvas)
                                .foregroundColor(isSel ? .white : PaperTheme.ink)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(isSel ? Color.clear : PaperTheme.cardBorder))
                                .cornerRadius(8)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HStack(spacing: 8) {
                        Text(selMode == "due" ? "\(target.label)" : "Starts \(target.label) · daily until done")
                            .font(.caption)
                            .foregroundColor(PaperTheme.muted)
                            .lineLimit(1)
                        Spacer()
                        Button {
                            requirePhotos[chore.id] = !reqPhoto
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: reqPhoto ? "checkmark.square.fill" : "square")
                                Image(systemName: "camera.fill")
                            }
                            .font(.caption.bold())
                        }
                        .buttonStyle(.bordered)
                        .tint(reqPhoto ? PaperTheme.terracotta : PaperTheme.muted)
                        .controlSize(.small)
                        .accessibilityLabel("Take photo for \(chore.title)")

                        Button("Assign \(TriagePopout.dayShort[selDay])") {
                            Task {
                                await api.triageChore(
                                    chore.id,
                                    scheduleType: "once",
                                    dueTime: "12:00",
                                    requirePhoto: reqPhoto,
                                    weekday: selDay,
                                    onceDate: target.iso,
                                    dateMode: selMode
                                )
                                if (api.status?.triage?.chores ?? []).isEmpty {
                                    onDismiss()
                                }
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(PaperTheme.sage)
                        .controlSize(.small)
                    }
                }
                .padding(14)
                .background(PaperTheme.card)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(PaperTheme.cardBorder))
                .cornerRadius(16)
            }
        }
    }
}
