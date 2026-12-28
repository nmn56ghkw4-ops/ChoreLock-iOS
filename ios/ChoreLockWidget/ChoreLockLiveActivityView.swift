import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Event-Driven Daily / Proof / Timer / Math-Gate Live Activity

struct DailyChoresLiveActivity: View {
    let state: DailyChoresAttributes.ContentState
    @Environment(\.colorScheme) private var colorScheme

    private var isDark: Bool { colorScheme == .dark }
    private var primaryText: Color { isDark ? WidgetPalette.darkInk : WidgetPalette.lightInk }
    private var secondaryText: Color { isDark ? WidgetPalette.darkMuted : WidgetPalette.lightMuted }
    private var rowFill: Color { isDark ? Color.white.opacity(0.08) : WidgetPalette.lightCard.opacity(0.9) }
    private var rowBorder: Color { isDark ? Color.white.opacity(0.12) : WidgetPalette.lightInk.opacity(0.08) }
    private var bgTint: Color { (isDark ? WidgetPalette.darkBg : WidgetPalette.lightBg).opacity(0.92) }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            // Header: Score + active 60fps ticking timer (if any) + Off Day badge
            HStack(alignment: .center, spacing: 8) {
                if let active = state.activeTimer {
                    HStack(spacing: 5) {
                        Image(systemName: active.label == "Sweep" ? "timer" : "clock.badge.exclamationmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(WidgetPalette.terracotta)
                        Text(active.label)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(secondaryText)
                        Text(timerInterval: Date()...active.target, countsDown: true)
                            .font(.system(size: 17, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(primaryText)
                    }
                } else {
                    Text("Today \(state.score100)/100")
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(primaryText)
                }

                if state.isOffDay {
                    Text("OFF DAY")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(WidgetPalette.amber)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(WidgetPalette.amber.opacity(0.18), in: Capsule())
                }
                Spacer(minLength: 0)
                Text(state.headline)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(secondaryText)
                    .lineLimit(1)
            }

            // Lock Screen 3-chip Math Friction Gate (when delaying essentials)
            if state.tier == "FRICTION", let question = state.mathQuestion, let answer = state.mathAnswer, !state.mathChoices.isEmpty {
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Pause · \(question) = ?")
                            .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(primaryText)
                        Text("Pass \(state.frictionPassesToday)/\(state.frictionMaxPasses) before 20m cooldown")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(secondaryText)
                    }
                    Spacer(minLength: 4)
                    ForEach(state.mathChoices, id: \.self) { choice in
                        Button(intent: AnswerFrictionMathIntent(chosen: choice, correct: answer)) {
                            Text("\(choice)")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundStyle(primaryText)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    Capsule()
                                        .fill(WidgetPalette.terracotta.opacity(0.20))
                                        .overlay(Capsule().strokeBorder(WidgetPalette.terracotta.opacity(0.5), lineWidth: 1))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(rowFill)
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(WidgetPalette.terracotta.opacity(0.45), lineWidth: 1))
                )
            }

            // Multi-step Photo Proof Banner (Kitchen split proof or Before/After ready)
            if !state.kitchenPrompt.isEmpty {
                Link(destination: ChoreLockSharedConfig.kitchenURL) {
                    HStack(spacing: 6) {
                        Image(systemName: "camera.viewfinder")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(WidgetPalette.terracotta)
                        Text(state.kitchenPrompt)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(primaryText)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text("Snap")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(WidgetPalette.terracotta)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(rowFill).overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(rowBorder, lineWidth: 0.75)))
                }
                .buttonStyle(.plain)
            } else if let baId = state.beforeAfterChoreId, let baTitle = state.beforeAfterChoreTitle, let readyAt = state.beforeAfterReadyAt {
                Link(destination: verifyURL(baId)) {
                    HStack(spacing: 6) {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(WidgetPalette.terracotta)
                        Text(readyAt > Date() ? "\(baTitle): after photo ready soon" : "\(baTitle): Ready for after photo!")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(primaryText)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Text("Open")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(WidgetPalette.terracotta)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(rowFill).overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(rowBorder, lineWidth: 0.75)))
                }
                .buttonStyle(.plain)
            }

            // Active chores (Urgent pinned top, up to 3 rows when banner present else 4)
            let maxRows = (state.tier == "FRICTION" || !state.kitchenPrompt.isEmpty) ? 2 : 3
            if state.items.isEmpty {
                if state.journalRequiredTonight {
                    Link(destination: ChoreLockSharedConfig.journalURL) {
                        HStack(spacing: 6) {
                            Image(systemName: "book.closed.fill").foregroundStyle(WidgetPalette.amber)
                            Text("Essentials cleared · Tap to finish tonight's journal")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(primaryText)
                        }
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.seal.fill").foregroundStyle(WidgetPalette.sage)
                        Text("All obligations cleared")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(primaryText)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 6)
                }
            } else {
                ForEach(state.items.prefix(maxRows)) { row in
                    HStack(spacing: 7) {
                        Link(destination: verifyURL(row.id)) {
                            HStack(spacing: 6) {
                                priorityGlyph(row.priority)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(row.title)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(primaryText)
                                        .lineLimit(1)
                                    if !row.proofStage.isEmpty {
                                        Text(row.proofStage)
                                            .font(.system(size: 9.5, weight: .medium))
                                            .foregroundStyle(WidgetPalette.terracotta)
                                            .lineLimit(1)
                                    } else if row.minutesLate >= 15 {
                                        Text(row.minutesLate >= 60 ? "\(row.minutesLate / 60)h \(row.minutesLate % 60)m late" : "\(row.minutesLate)m late")
                                            .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                                            .foregroundStyle(WidgetPalette.crimson)
                                    }
                                }
                                Spacer(minLength: 2)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if row.requirePhoto {
                            Link(destination: verifyURL(row.id)) {
                                HStack(spacing: 3) {
                                    Image(systemName: "camera.fill").font(.system(size: 9.5, weight: .bold))
                                    Text("Verify").font(.system(size: 10.5, weight: .bold))
                                }
                                .foregroundStyle(WidgetPalette.terracotta)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule()
                                        .fill(WidgetPalette.terracotta.opacity(0.18))
                                        .overlay(Capsule().strokeBorder(WidgetPalette.terracotta.opacity(0.45), lineWidth: 0.9))
                                )
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button(intent: CompleteChoreIntent(choreId: row.id, choreTitle: row.title, requirePhoto: false)) {
                                HStack(spacing: 3) {
                                    Image(systemName: "checkmark").font(.system(size: 9.5, weight: .bold))
                                    Text("Done").font(.system(size: 10.5, weight: .bold))
                                }
                                .foregroundStyle(WidgetPalette.sage)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule()
                                        .fill(WidgetPalette.sage.opacity(0.18))
                                        .overlay(Capsule().strokeBorder(WidgetPalette.sage.opacity(0.45), lineWidth: 0.9))
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(rowFill)
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(rowBorder, lineWidth: 0.75))
                    )
                }
            }
        }
        .padding(12)
        .activityBackgroundTint(bgTint)
        .activitySystemActionForegroundColor(primaryText)
    }

    private func verifyURL(_ choreId: Int) -> URL {
        ChoreLockSharedConfig.verifyURL(choreId: choreId) ?? URL(string: "chorelock://verify/\(choreId)")!
    }

    @ViewBuilder
    private func priorityGlyph(_ priority: String) -> some View {
        switch priority.lowercased() {
        case "urgent":
            Image(systemName: "flame.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(WidgetPalette.crimson)
        case "important":
            Image(systemName: "exclamationmark.circle.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(WidgetPalette.amber)
        default:
            Circle().fill(WidgetPalette.sage).frame(width: 6, height: 6)
        }
    }
}

// MARK: - Smart Store Live Activity (Aisle-Ordered Purchases + Store Errands + 1-Tap Undo)

struct StoreShoppingLiveActivity: View {
    let state: StoreShoppingAttributes.ContentState
    @Environment(\.colorScheme) private var colorScheme

    private var isDark: Bool { colorScheme == .dark }
    private var primaryText: Color { isDark ? WidgetPalette.darkInk : WidgetPalette.lightInk }
    private var secondaryText: Color { isDark ? WidgetPalette.darkMuted : WidgetPalette.lightMuted }
    private var rowFill: Color { isDark ? Color.white.opacity(0.08) : WidgetPalette.lightCard.opacity(0.9) }
    private var rowBorder: Color { isDark ? Color.white.opacity(0.12) : WidgetPalette.lightInk.opacity(0.08) }
    private var bgTint: Color { (isDark ? WidgetPalette.darkBg : WidgetPalette.lightBg).opacity(0.92) }

    private var openListURL: URL {
        ChoreLockSharedConfig.storeURL(storeName: state.storeName) ?? URL(string: "chorelock://store")!
    }

    var body: some View {
        let openErrands = state.errands.filter { !$0.done }
        let headerCount = openErrands.isEmpty
            ? "\(state.totalOpen) left"
            : "\(state.totalOpen) items + \(openErrands.count) errand"

        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .center, spacing: 6) {
                Text("🛒 \(state.storeName) · \(headerCount)")
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundStyle(primaryText)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let lastId = state.lastCheckedItemId, let lastName = state.lastCheckedItemName {
                    Button(intent: ToggleShopItemIntent(
                        itemId: lastId,
                        itemName: lastName,
                        currentlyChecked: true,
                        storeName: state.storeName
                    )) {
                        Label("Undo", systemImage: "arrow.uturn.backward")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(WidgetPalette.amber)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(WidgetPalette.amber.opacity(0.18)))
                    }
                    .buttonStyle(.plain)
                }
                Link(destination: openListURL) {
                    Text("Open")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(WidgetPalette.terracotta)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule()
                                .fill(WidgetPalette.terracotta.opacity(0.18))
                                .overlay(Capsule().strokeBorder(WidgetPalette.terracotta.opacity(0.45), lineWidth: 0.9))
                        )
                }
                .buttonStyle(.plain)
            }

            let unchecked = state.items.filter { !$0.checked }
            if unchecked.isEmpty && openErrands.isEmpty {
                Text("All items & errands complete")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(WidgetPalette.sage)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 6)
            } else {
                // Store-matched Life errands pinned cleanly at top if present
                ForEach(openErrands.prefix(1)) { errand in
                    HStack(spacing: 8) {
                        Button(intent: ToggleTodoIntent(todoId: errand.id, todoTitle: errand.title, storeName: state.storeName)) {
                            Image(systemName: "star.circle")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(WidgetPalette.amber)
                        }
                        .buttonStyle(.plain)
                        Text("Errand: \(errand.title)")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(primaryText)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5.5)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(rowFill)
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(WidgetPalette.amber.opacity(0.4), lineWidth: 0.85))
                    )
                }

                // Aisle-sorted purchases with quantity & aisle chip
                let itemCap = openErrands.isEmpty ? 4 : 3
                ForEach(unchecked.prefix(itemCap)) { row in
                    HStack(spacing: 8) {
                        Button(intent: ToggleShopItemIntent(
                            itemId: row.id,
                            itemName: row.name,
                            currentlyChecked: row.checked,
                            storeName: state.storeName
                        )) {
                            Image(systemName: row.checked ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(row.checked ? WidgetPalette.sage : secondaryText)
                        }
                        .buttonStyle(.plain)
                        Text(row.quantity.isEmpty ? row.name : "\(row.name) (\(row.quantity))")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(primaryText)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        if !row.aisle.isEmpty {
                            Text(row.aisle)
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(secondaryText)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(rowBorder))
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5.5)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(rowFill)
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(rowBorder, lineWidth: 0.75))
                    )
                }
            }
        }
        .padding(12)
        .activityBackgroundTint(bgTint)
        .activitySystemActionForegroundColor(primaryText)
    }
}

// MARK: - Live Activity Configurations (Dynamic Island prioritizes active timer)

struct DailyChoresLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DailyChoresAttributes.self) { context in
            DailyChoresLiveActivity(state: context.state)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        if let active = context.state.activeTimer {
                            Text(active.label.uppercased())
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(.orange)
                            Text(timerInterval: Date()...active.target, countsDown: true)
                                .font(.system(size: 19, weight: .bold, design: .monospaced))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                        } else {
                            Text("\(context.state.score100)/100")
                                .font(.system(size: 20, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white)
                            if context.state.isOffDay {
                                Text("Off Day").font(.caption2.weight(.bold)).foregroundStyle(.orange)
                            }
                        }
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(context.state.requirementsRemaining.isEmpty
                         ? "\(context.state.items.count) left"
                         : "\(context.state.requirementsRemaining.count) essential")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.85))
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if let first = context.state.items.first {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(first.priority == "urgent" ? Color.red : Color.green)
                                .frame(width: 6, height: 6)
                            Text(first.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            if first.requirePhoto {
                                Link(destination: ChoreLockSharedConfig.verifyURL(choreId: first.id) ?? URL(string: "chorelock://verify/\(first.id)")!) {
                                    Text("Verify")
                                        .font(.caption.bold())
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(Color.orange, in: Capsule())
                                }
                            } else {
                                Button(intent: CompleteChoreIntent(choreId: first.id, choreTitle: first.title, requirePhoto: false)) {
                                    Text("Done")
                                        .font(.caption.bold())
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(Color.green, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    } else {
                        Text(context.state.headline)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                }
            } compactLeading: {
                if let active = context.state.activeTimer {
                    Image(systemName: active.label == "Sweep" ? "timer" : "clock.fill")
                        .foregroundStyle(.orange)
                } else {
                    Text("\(context.state.score100)")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                }
            } compactTrailing: {
                if let active = context.state.activeTimer {
                    Text(timerInterval: Date()...active.target, countsDown: true)
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(.orange)
                        .frame(maxWidth: 48)
                } else if context.state.items.isEmpty {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                } else {
                    Text("\(context.state.items.count)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.9))
                }
            } minimal: {
                if let active = context.state.activeTimer {
                    Image(systemName: active.label == "Sweep" ? "timer" : "clock.fill")
                        .foregroundStyle(.orange)
                } else {
                    Text("\(context.state.score100)")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                }
            }
        }
    }
}

struct StoreShoppingLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: StoreShoppingAttributes.self) { context in
            StoreShoppingLiveActivity(state: context.state)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.storeName)
                            .font(.headline)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(context.state.openErrandsCount > 0
                             ? "\(context.state.totalOpen) items + \(context.state.openErrandsCount) errand"
                             : "\(context.state.totalOpen) left")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let url = ChoreLockSharedConfig.storeURL(storeName: context.state.storeName) {
                        Link(destination: url) {
                            Text("Open")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.orange, in: Capsule())
                        }
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(context.state.items.filter { !$0.checked }.prefix(2)) { row in
                            HStack(spacing: 6) {
                                Button(intent: ToggleShopItemIntent(
                                    itemId: row.id,
                                    itemName: row.name,
                                    currentlyChecked: row.checked,
                                    storeName: context.state.storeName
                                )) {
                                    Image(systemName: "circle").foregroundStyle(.white)
                                }
                                .buttonStyle(.plain)
                                Text(row.name)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                                if !row.aisle.isEmpty {
                                    Text(row.aisle).font(.caption2).foregroundStyle(.white.opacity(0.7))
                                }
                            }
                        }
                    }
                }
            } compactLeading: {
                Text("🛒")
            } compactTrailing: {
                Text("\(context.state.totalOpen + context.state.openErrandsCount)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
            } minimal: {
                Text("🛒")
            }
        }
    }
}
