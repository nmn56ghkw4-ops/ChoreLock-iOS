import SwiftUI

// MARK: - Unified Proof Status Model & Pill

enum ChoreProofState: Equatable {
    case idle
    case savedOnPhone(error: String?)
    case checking
    case needsAnotherAngle(String)
    case oneThingLeft(String)
    case verified(String)

    var label: String {
        switch self {
        case .idle: return ""
        case .savedOnPhone: return "Saved on phone"
        case .checking: return "Checking"
        case .needsAnotherAngle: return "Need another angle"
        case .oneThingLeft: return "One thing left"
        case .verified: return "Verified"
        }
    }

    var detail: String? {
        switch self {
        case .idle: return nil
        case .savedOnPhone(let err): return err
        case .checking: return nil
        case .needsAnotherAngle(let msg): return msg
        case .oneThingLeft(let msg): return msg
        case .verified(let msg): return msg
        }
    }

    var tint: Color {
        switch self {
        case .idle: return PaperTheme.muted
        case .savedOnPhone: return PaperTheme.accent
        case .checking: return PaperTheme.accent
        case .needsAnotherAngle: return PaperTheme.amber
        case .oneThingLeft: return PaperTheme.crimson
        case .verified: return PaperTheme.sage
        }
    }

    var icon: String {
        switch self {
        case .idle: return "camera.fill"
        case .savedOnPhone: return "icloud.and.arrow.up.fill"
        case .checking: return "sparkles"
        case .needsAnotherAngle: return "camera.viewfinder"
        case .oneThingLeft: return "exclamationmark.circle.fill"
        case .verified: return "checkmark.seal.fill"
        }
    }
}

struct VerificationStatusPill: View {
    let state: ChoreProofState

    var body: some View {
        if state != .idle {
            HStack(spacing: 4) {
                if case .checking = state {
                    ProgressView()
                        .scaleEffect(0.65)
                        .tint(state.tint)
                } else {
                    Image(systemName: state.icon)
                        .font(.caption2.weight(.semibold))
                }
                Text(state.label)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundColor(state.tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(state.tint.opacity(0.14))
            .overlay(Capsule().stroke(state.tint.opacity(0.28), lineWidth: 1))
            .clipShape(Capsule())
        }
    }
}

// MARK: - Authoritative Animated Lock Glyph

struct UnlockStatusLockGlyph: View {
    let isUnlocked: Bool
    let isLockedNow: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var tint: Color {
        if isLockedNow { return PaperTheme.crimson }
        if isUnlocked { return PaperTheme.sage }
        return PaperTheme.amber
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(tint.opacity(0.15))
                .frame(width: 40, height: 40)
            Circle()
                .stroke(tint.opacity(0.35), lineWidth: 1.2)
                .frame(width: 40, height: 40)

            // Shackle + lock body drawn as coordinated vectors
            ZStack {
                // Shackle
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .trim(from: 0.0, to: 0.58)
                    .stroke(tint, style: StrokeStyle(lineWidth: 2.3, lineCap: .round))
                    .frame(width: 12, height: 14)
                    .rotationEffect(.degrees(isUnlocked ? -24 : 0), anchor: .bottomTrailing)
                    .offset(x: isUnlocked ? 2.5 : 0, y: isUnlocked ? -7.5 : -5.5)

                // Body
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(tint)
                    .frame(width: 17, height: 13)
                    .offset(y: 4)

                // Keyhole dot
                Circle()
                    .fill(PaperTheme.canvas)
                    .frame(width: 3.5, height: 3.5)
                    .offset(y: 4)
            }
            .animation(
                reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.68),
                value: isUnlocked
            )
        }
        .accessibilityLabel(isLockedNow ? "Phone locked" : (isUnlocked ? "Phone unlocked" : "Requirements remaining"))
    }
}

// MARK: - Original Coordinated Layered Vector Artwork (Bed, Dishes, Litter)

enum DailyAnchorArtKind {
    case bed
    case dishes
    case litter

    static func from(title: String) -> DailyAnchorArtKind? {
        let low = title.lowercased()
        if low.contains("bed") && !low.contains("sheet") { return .bed }
        if low.contains("dish") || low.contains("sink") { return .dishes }
        if low.contains("litter") { return .litter }
        return nil
    }
}

struct ChoreHeroArtworkView: View {
    let kind: DailyAnchorArtKind
    let isVerified: Bool
    var partialProgress: Double = 0.0 // e.g., 0.5 when sink is verified and dishwasher remains
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var strokeColor: Color {
        isVerified ? PaperTheme.sage : PaperTheme.ink.opacity(0.85)
    }

    private var fillAccent: Color {
        isVerified ? PaperTheme.sage : PaperTheme.accent
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            (isVerified ? PaperTheme.sage : PaperTheme.accent).opacity(isVerified ? 0.18 : 0.10),
                            PaperTheme.elevated.opacity(0.92),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .stroke((isVerified ? PaperTheme.sage : PaperTheme.cardBorder).opacity(isVerified ? 0.45 : 1.0), lineWidth: 1)
                )

            Group {
                switch kind {
                case .bed:
                    bedArtwork
                case .dishes:
                    dishesArtwork
                case .litter:
                    litterArtwork
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.52, dampingFraction: 0.74), value: isVerified)
            .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.8), value: partialProgress)
        }
        .frame(width: 66, height: 66)
    }

    // 1. Bed: Headboard, two pillows, layered duvet that smoothly settles across the mattress
    private var bedArtwork: some View {
        ZStack {
            // Headboard
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(strokeColor.opacity(0.75), lineWidth: 2)
                .frame(width: 44, height: 14)
                .offset(y: -14)

            // Two pillows (straighten when verified)
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .fill(fillAccent.opacity(isVerified ? 0.34 : 0.16))
                    .overlay(RoundedRectangle(cornerRadius: 3.5).stroke(strokeColor, lineWidth: 1.8))
                    .frame(width: 17, height: 9)
                    .rotationEffect(.degrees(isVerified ? 0 : -7))
                RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                    .fill(fillAccent.opacity(isVerified ? 0.34 : 0.16))
                    .overlay(RoundedRectangle(cornerRadius: 3.5).stroke(strokeColor, lineWidth: 1.8))
                    .frame(width: 17, height: 9)
                    .rotationEffect(.degrees(isVerified ? 0 : 8))
            }
            .offset(y: -8)

            // Mattress base
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(PaperTheme.card)
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(strokeColor, lineWidth: 2))
                .frame(width: 46, height: 24)
                .offset(y: 7)

            // Layered duvet settling over bed
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(fillAccent.opacity(isVerified ? 0.42 : 0.20))
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(fillAccent, lineWidth: 1.8)
                )
                .frame(width: 42, height: isVerified ? 19 : 11)
                .rotationEffect(.degrees(isVerified ? 0 : -4))
                .offset(x: isVerified ? 0 : 2, y: isVerified ? 9 : 13)

            // Folded top cuff line on duvet
            Capsule()
                .fill(strokeColor.opacity(0.65))
                .frame(width: isVerified ? 36 : 24, height: 1.8)
                .offset(y: isVerified ? 2 : 10)

            // Subtle verified sparkle
            if isVerified {
                Image(systemName: "sparkle")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(PaperTheme.sage)
                    .offset(x: 20, y: -19)
                    .transition(.scale.combined(with: .opacity))
            }
        }
    }

    // 2. Dishes & Sink: Basin + sliding rack that glides cleanly into place
    private var dishesArtwork: some View {
        ZStack {
            // Basin / dishwasher frame
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(PaperTheme.card)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(strokeColor, lineWidth: 2))
                .frame(width: 44, height: 34)
                .offset(y: 4)

            // Faucet arc on top left
            Path { p in
                p.move(to: CGPoint(x: 16, y: 18))
                p.addLine(to: CGPoint(x: 16, y: 11))
                p.addQuadCurve(to: CGPoint(x: 25, y: 11), control: CGPoint(x: 20.5, y: 6))
                p.addLine(to: CGPoint(x: 25, y: 14))
            }
            .stroke(strokeColor, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))

            // Sliding rack / plate dividers (slide neatly into place when verified or partial)
            let rackOffset: CGFloat = isVerified ? 0 : (partialProgress > 0 ? 4 : 9)
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(fillAccent.opacity(isVerified ? 0.55 : 0.28))
                        .overlay(
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .stroke(fillAccent, lineWidth: 1.5)
                        )
                        .frame(width: 8, height: 14)
                }
            }
            .offset(x: rackOffset, y: 5)

            // Bottom rack rail
            Capsule()
                .fill(strokeColor.opacity(0.65))
                .frame(width: 34, height: 2)
                .offset(y: 14)

            if isVerified {
                Image(systemName: "sparkle")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(PaperTheme.sage)
                    .offset(x: 19, y: -17)
                    .transition(.scale.combined(with: .opacity))
            } else if partialProgress > 0 {
                // Half-verified indicator dot
                Circle()
                    .fill(PaperTheme.sage)
                    .frame(width: 8, height: 8)
                    .offset(x: 18, y: -16)
            }
        }
    }

    // 3. Litter Box: Tray + curved scoop leaving a clean swept arc
    private var litterArtwork: some View {
        ZStack {
            // Tray walls (trapezoid-like rounded basin)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(PaperTheme.card)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(strokeColor, lineWidth: 2))
                .frame(width: 44, height: 24)
                .offset(y: 8)

            // Clean swept arc inside litter bed
            Path { p in
                p.move(to: CGPoint(x: 15, y: 40))
                p.addQuadCurve(
                    to: CGPoint(x: 51, y: 40),
                    control: CGPoint(x: 33, y: isVerified ? 35 : 44)
                )
            }
            .stroke(fillAccent, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))

            // Scoop handle & head (sweeps cleanly across and lifts away when verified)
            ZStack {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(fillAccent.opacity(0.32))
                    .overlay(RoundedRectangle(cornerRadius: 3).stroke(strokeColor, lineWidth: 1.8))
                    .frame(width: 14, height: 11)
                    .offset(x: -5, y: 2)
                Capsule()
                    .fill(strokeColor)
                    .frame(width: 16, height: 2.6)
                    .rotationEffect(.degrees(-32))
                    .offset(x: 7, y: -5)
            }
            .offset(x: isVerified ? 10 : -4, y: isVerified ? -12 : -4)
            .rotationEffect(.degrees(isVerified ? 12 : -8))

            if isVerified {
                Image(systemName: "sparkle")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(PaperTheme.sage)
                    .offset(x: -18, y: -15)
                    .transition(.scale.combined(with: .opacity))
            }
        }
    }
}

// MARK: - Home Hero Daily Anchor Card

struct DailyAnchorHeroCard<MenuContent: View>: View {
    let chore: Chore
    let proofState: ChoreProofState
    let kitchenCheck: KitchenCheckInfo?
    let onPrimaryTap: () -> Void
    let onOpenDetail: () -> Void
    @ViewBuilder let menuContent: () -> MenuContent

    private var artKind: DailyAnchorArtKind {
        DailyAnchorArtKind.from(title: chore.title) ?? .bed
    }

    private var isDishes: Bool { artKind == .dishes }

    private var effectiveState: ChoreProofState {
        if proofState != .idle { return proofState }
        if chore.completedToday {
            let reason = chore.completion?.geminiReason ?? "Verified"
            return .verified(reason)
        }
        if let att = chore.lastAttempt {
            let st = att.verdictStatus ?? (att.passed == 1 ? "complete" : "needs_attention")
            if st == "unclear" { return .needsAnotherAngle(att.reason) }
            if att.passed == 0 { return .oneThingLeft(att.reason) }
        }
        return .idle
    }

    private var partialKitchenProgress: Double {
        guard isDishes, let kc = kitchenCheck, !chore.completedToday else { return 0 }
        let sOk = kc.sinkOk == true
        let dOk = kc.dishwasherOk == true
        if sOk != dOk { return 0.5 }
        return 0
    }

    private var kitchenPartialPill: String? {
        guard isDishes, let kc = kitchenCheck, !chore.completedToday else { return nil }
        if kc.sinkOk == true && kc.dishwasherOk != true { return "Sink done" }
        if kc.dishwasherOk == true && kc.sinkOk != true { return "Dishwasher done" }
        return nil
    }

    private var isSavedOffline: Bool {
        if case .savedOnPhone = effectiveState { return true }
        return false
    }

    private var actionLabel: String {
        if chore.completedToday { return "Done" }
        switch effectiveState {
        case .savedOnPhone: return "Retry"
        case .checking: return "Checking"
        case .needsAnotherAngle: return "Retake"
        case .oneThingLeft: return "Verify"
        default:
            if isDishes, let kc = kitchenCheck {
                if kc.sinkOk == true && kc.dishwasherOk != true { return "Dishwasher" }
                if kc.dishwasherOk == true && kc.sinkOk != true { return "Sink" }
            }
            return "Verify"
        }
    }

    private var formattedDueTime: String? {
        guard let raw = chore.dueTime?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let parts = raw.split(separator: ":")
        guard parts.count >= 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return raw }
        let period = h >= 12 ? "PM" : "AM"
        let h12 = h % 12 == 0 ? 12 : h % 12
        return m == 0 ? "\(h12) \(period)" : String(format: "%d:%02d %@", h12, m, period)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button(action: onOpenDetail) {
                HStack(alignment: .center, spacing: 12) {
                    ChoreHeroArtworkView(
                        kind: artKind,
                        isVerified: chore.completedToday,
                        partialProgress: partialKitchenProgress
                    )
                    .scaleEffect(56.0 / 66.0)
                    .frame(width: 56, height: 56)

                    VStack(alignment: .leading, spacing: 7) {
                        Text(chore.title)
                            .font(.headline.weight(.semibold))
                            .foregroundColor(chore.completedToday ? PaperTheme.muted : PaperTheme.ink)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.leading)

                        pillRow
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain)

            HStack(spacing: 4) {
                trailingActionButton
                PrecisionOverflowMenu(title: chore.title) { menuContent() }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .liquidGlassCard(
            cornerRadius: 18,
            tint: chore.completedToday ? PaperTheme.sage : (effectiveState == .idle ? .clear : effectiveState.tint)
        )
        .contextMenu {
            menuContent()
        }
    }

    @ViewBuilder
    private var pillRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                if let pts = chore.points, pts > 0 {
                    MetadataPill(
                        text: "+\(pts)",
                        tint: chore.completedToday ? PaperTheme.sage : PaperTheme.accent
                    )
                }
                if let timeStr = formattedDueTime, !chore.completedToday {
                    MetadataPill(text: timeStr, icon: "clock", tint: PaperTheme.muted)
                }
                if let partial = kitchenPartialPill {
                    MetadataPill(text: partial, icon: "checkmark", tint: PaperTheme.sage)
                }
                if effectiveState != .idle {
                    VerificationStatusPill(state: effectiveState)
                }
                if let daysAgo = chore.daysSinceDone, !chore.completedToday, chore.scheduleType == "interval", daysAgo >= 1 {
                    MetadataPill(text: "Last done \(daysAgo)d ago", icon: "clock.arrow.circlepath", tint: PaperTheme.muted)
                }
            }
        }
    }

    @ViewBuilder
    private var trailingActionButton: some View {
        if !chore.completedToday {
            Button(action: onPrimaryTap) {
                HStack(spacing: 5) {
                    Image(systemName: isSavedOffline ? "arrow.clockwise" : "camera.fill")
                        .font(.caption.weight(.semibold))
                    Text(actionLabel)
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                }
                .foregroundColor(PaperTheme.accentInk)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(PaperTheme.accentFill)
                .clipShape(Capsule())
            }
            .buttonStyle(GlassPressButtonStyle())
            .fixedSize()
        } else {
            Button(action: onOpenDetail) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2.weight(.semibold))
                    .foregroundColor(PaperTheme.sage)
            }
            .buttonStyle(.plain)
            .fixedSize()
        }
    }
}

// MARK: - Brief Non-Blocking Inline Completion Toast & Status Banner

struct InlineCompletionToast: View {
    let title: String
    let message: String
    let isUnlockEvent: Bool
    let onDismiss: () -> Void

    var body: some View {
        VStack {
            HStack(spacing: 10) {
                AppIconBadge(
                    systemName: isUnlockEvent ? "lock.open.fill" : "checkmark.circle.fill",
                    tint: PaperTheme.sage,
                    size: 30,
                    shape: .circle
                )
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(PaperTheme.ink)
                        .lineLimit(1)
                    if !message.isEmpty {
                        Text(message)
                            .font(.caption)
                            .foregroundColor(PaperTheme.muted)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 4)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .liquidGlassCard(cornerRadius: 16, tint: PaperTheme.sage)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .onTapGesture { onDismiss() }
            Spacer()
        }
        .allowsHitTesting(true)
    }
}

struct InlineStatusBanner: View {
    let message: String
    let isError: Bool
    let onDismiss: () -> Void

    private var tint: Color {
        if isError { return PaperTheme.crimson }
        if message.localizedCaseInsensitiveContains("offline") { return PaperTheme.amber }
        return PaperTheme.sage
    }

    private var iconName: String {
        if isError { return "exclamationmark.triangle.fill" }
        if message.localizedCaseInsensitiveContains("offline") { return "icloud.slash.fill" }
        return "checkmark.circle.fill"
    }

    var body: some View {
        VStack {
            HStack(spacing: 10) {
                AppIconBadge(systemName: iconName, tint: tint, size: 28, shape: .circle)
                Text(message)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(PaperTheme.ink)
                    .lineLimit(2)
                Spacer(minLength: 4)
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(PaperTheme.muted)
                        .padding(6)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .liquidGlassCard(cornerRadius: 14, tint: tint)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .onTapGesture { onDismiss() }
            Spacer()
        }
        .allowsHitTesting(true)
    }
}
