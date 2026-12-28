import SwiftUI
import UIKit

enum PrecisionType {
    static let eyebrow: Font = .system(size: 10, weight: .semibold, design: .monospaced)
    static let monoSmall: Font = .system(size: 11, weight: .medium, design: .monospaced)
    static let monoReadout: Font = .system(size: 12, weight: .semibold, design: .monospaced)
    static let monoMetric: Font = .system(size: 24, weight: .bold, design: .monospaced)
    static let rowTitle: Font = .system(size: 16, weight: .semibold, design: .default)
    static let heroTitle: Font = .system(size: 28, weight: .bold, design: .default)
}

struct PrecisionOverflowMenu<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        Menu { content() } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(PaperTheme.muted)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Options for \(title)")
    }
}

struct DotMatrixMeter: View {
    let progress: Double
    var rows: Int = 3
    var columns: Int = 28
    var activeColor: Color = PaperTheme.dotActive
    var inactiveColor: Color = PaperTheme.dotInactive
    var dotSize: CGFloat = 3.5
    var spacing: CGFloat = 3.0

    @Environment(\.displayScale) private var scale

    var body: some View {
        let fraction = progress.isFinite ? min(1, max(0, progress)) : 0
        let height = CGFloat(rows) * dotSize + CGFloat(max(0, rows - 1)) * spacing
        Canvas { context, size in
            guard rows > 0, columns > 0, size.width > 0, dotSize > 0 else { return }
            let lit = Int((fraction * Double(columns)).rounded())
            // Snap each origin independently so rounding never accumulates across the row.
            let diameter = floor(min(dotSize, size.width / CGFloat(columns)) * scale) / scale
            let strideX = (size.width - diameter) / CGFloat(max(1, columns - 1))
            var active = Path()
            var inactive = Path()
            for column in 0..<columns {
                let origin = columns == 1 ? (size.width - diameter) / 2 : CGFloat(column) * strideX
                let x = (origin * scale).rounded() / scale
                for row in 0..<rows {
                    let center = CGFloat(row) * (dotSize + spacing) + dotSize / 2
                    let y = ((center - diameter / 2) * scale).rounded() / scale
                    let rect = CGRect(x: x, y: y, width: diameter, height: diameter)
                    if column < lit {
                        active.addEllipse(in: rect)
                    } else {
                        inactive.addEllipse(in: rect)
                    }
                }
            }
            context.fill(inactive, with: .color(inactiveColor))
            context.fill(active, with: .color(activeColor))
        }
        .frame(maxWidth: .infinity)
        .frame(height: max(0, height))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Progress")
        .accessibilityValue(Text(fraction, format: .percent.precision(.fractionLength(0))))
    }
}

struct PrecisionLED: View {
    let color: Color
    var size: CGFloat = 7

    var body: some View {
        Circle().fill(color)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct PrecisionHardwareKey: View {
    let title: String
    var filled: Bool = false
    var fillColor: Color = PaperTheme.actionFill
    var compact: Bool = true
    let action: () -> Void

    @Environment(\.pixelLength) private var pixel

    var body: some View {
        let key = RoundedRectangle(cornerRadius: 4)
        Button(action: action) {
            Text(title.uppercased())
                .font((compact ? PrecisionType.monoSmall : PrecisionType.monoReadout).weight(.bold))
                .tracking(0.6)
                .lineLimit(1)
                .foregroundStyle(filled ? PaperTheme.accentInk : PaperTheme.ink)
                .padding(.horizontal, compact ? 12 : 18)
                .frame(minHeight: compact ? 30 : 44)
                .background(filled ? fillColor : Color.clear, in: key)
                .overlay(key.strokeBorder(filled ? Color.clear : PaperTheme.hairline, lineWidth: pixel))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(GlassPressButtonStyle())
        .accessibilityLabel(title)
    }
}

enum PrecisionShutterStyle {
    case primaryOrange, outlineCamera, outlinePlay, outlinePause, outlineCheck

    fileprivate var symbol: String {
        switch self {
        case .primaryOrange, .outlineCamera: return "camera.fill"
        case .outlinePlay: return "play.fill"
        case .outlinePause: return "pause.fill"
        case .outlineCheck: return "checkmark"
        }
    }
}

struct PrecisionShutterButton: View {
    let style: PrecisionShutterStyle
    var size: CGFloat = 38
    var accessibilityText: String
    let action: () -> Void

    @Environment(\.pixelLength) private var pixel

    var body: some View {
        let primary = style == .primaryOrange
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            Image(systemName: style.symbol)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(primary ? PaperTheme.accentInk : (style == .outlineCheck ? PaperTheme.sage : PaperTheme.dustyBlue))
                .offset(x: style == .outlinePlay ? size * 0.025 : 0)
                .frame(width: size, height: size)
                .background(primary ? PaperTheme.actionFill : Color.clear, in: Circle())
                .overlay(Circle().strokeBorder(primary ? Color.clear : PaperTheme.hairline,
                                               lineWidth: 1.2 * pixel))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(GlassPressButtonStyle())
        .accessibilityLabel(accessibilityText)
    }
}

struct PrecisionHardwareSwitch: View {
    let isOn: Bool
    var accessibilityText: String
    let action: () -> Void

    @Environment(\.pixelLength) private var pixel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Capsule()
                .fill(isOn ? PaperTheme.completionFill : PaperTheme.elevated)
                .frame(width: 46, height: 26)
                .overlay(Capsule().strokeBorder(isOn ? Color.clear : PaperTheme.hairline, lineWidth: pixel))
                .overlay {
                    Circle()
                        .fill(isOn ? PaperTheme.accentInk : PaperTheme.muted)
                        .frame(width: 20, height: 20)
                        .overlay {
                            if isOn {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 10, weight: .heavy))
                                    .foregroundStyle(PaperTheme.completionFill)
                            }
                        }
                        .offset(x: isOn ? 10 : -10)
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: isOn)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(GlassPressButtonStyle())
        .accessibilityLabel(accessibilityText)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
    }
}

struct PrecisionCheckbox: View {
    let checked: Bool
    var size: CGFloat = 20
    var accessibilityText: String
    let action: () -> Void

    @Environment(\.pixelLength) private var pixel

    var body: some View {
        let box = RoundedRectangle(cornerRadius: 3)
        Button(action: action) {
            box.fill(checked ? PaperTheme.ink : Color.clear)
                .overlay(box.strokeBorder(checked ? Color.clear : PaperTheme.muted, lineWidth: 1.5 * pixel))
                .frame(width: size, height: size)
                .overlay {
                    if checked {
                        Image(systemName: "checkmark")
                            .font(.system(size: size * 0.6, weight: .heavy))
                            .foregroundStyle(PaperTheme.canvas)
                    }
                }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(GlassPressButtonStyle())
        .accessibilityLabel(accessibilityText)
        .accessibilityValue(checked ? "Checked" : "Unchecked")
    }
}

/// Each shared edge belongs to the cell above or to its left in a zero-spacing grid.
struct PrecisionHairlineCell<Content: View>: View {
    var showRightDivider: Bool = false
    var showBottomDivider: Bool = false
    @ViewBuilder let content: () -> Content

    @Environment(\.pixelLength) private var pixel

    var body: some View {
        content()
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 78, alignment: .leading)
            .background(PaperTheme.card)
            .overlay(alignment: .trailing) {
                if showRightDivider { PaperTheme.hairline.frame(width: pixel) }
            }
            .overlay(alignment: .bottom) {
                if showBottomDivider { PaperTheme.hairline.frame(height: pixel) }
            }
    }
}

struct PrecisionBentoTile: View {
    let title: String
    let readout: String
    var ledColor: Color? = nil
    var ledOnTitleRow: Bool = true

    var body: some View {
        PrecisionHairlineCell {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(title.uppercased())
                        .font(PrecisionType.monoReadout.weight(.bold))
                        .tracking(0.6)
                        .foregroundStyle(PaperTheme.ink)
                    Spacer(minLength: 0)
                    if ledOnTitleRow, let ledColor { PrecisionLED(color: ledColor) }
                }
                HStack(spacing: 6) {
                    if !ledOnTitleRow, let ledColor { PrecisionLED(color: ledColor) }
                    Text(readout)
                        .font(PrecisionType.monoSmall)
                        .foregroundStyle(PaperTheme.muted)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.85)
        }
        .accessibilityElement(children: .combine)
    }
}

struct PrecisionDockedTimerBar: View {
    let title: String
    let remainingSeconds: Int
    let totalSeconds: Int
    let isRunning: Bool
    let onTogglePause: () -> Void
    var onTapBar: (() -> Void)? = nil

    @Environment(\.pixelLength) private var pixel

    private var remaining: Int { max(0, remainingSeconds) }
    private var elapsedFraction: Double {
        guard totalSeconds > 0 else { return 0 }
        return 1 - Double(min(remaining, totalSeconds)) / Double(totalSeconds)
    }

    private var readout: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title.uppercased())
                .font(PrecisionType.monoReadout)
                .tracking(0.5)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(String(format: "%02ld:%02ld", remaining / 60, remaining % 60))
                .font(PrecisionType.monoMetric)
                .monospacedDigit()
                .fixedSize()
        }
        .foregroundStyle(PaperTheme.ink)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                readout
                    .allowsHitTesting(false)
                PrecisionShutterButton(
                    style: isRunning ? .outlinePause : .outlinePlay,
                    accessibilityText: isRunning ? "Pause timer" : "Resume timer",
                    action: onTogglePause
                )
            }
            DotMatrixMeter(progress: elapsedFraction, rows: 2, columns: 36)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 14)
        .background {
            // Keep the bar action separate from the pause button.
            if let onTapBar {
                Button(action: onTapBar) {
                    Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open timer")
            }
        }
        .background(PaperTheme.elevated)
        .overlay(alignment: .top) { PaperTheme.hairline.frame(height: pixel) }
    }
}

struct PrecisionBottomDock<TabItem: Hashable>: View {
    let tabs: [(tab: TabItem, title: String, icon: String)]
    @Binding var selectedTab: TabItem
    let onAskTap: () -> Void

    @Environment(\.pixelLength) private var pixel

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs, id: \.tab) { item in
                let selected = selectedTab == item.tab
                Button {
                    selectedTab = item.tab
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: item.icon)
                            .font(.system(size: 18, weight: .medium))
                            .frame(height: 21)
                        Text(item.title)
                            .font(.system(size: 10, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(selected ? PaperTheme.accent : PaperTheme.muted)
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 50)
                    .contentShape(Rectangle())
                }
                .buttonStyle(GlassPressButtonStyle())
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            PaperTheme.hairline.frame(width: pixel, height: 30)
                .padding(.leading, 6)
            PrecisionHardwareKey(title: "ASK", filled: true, fillColor: PaperTheme.navigationFill, compact: true, action: onAskTap)
                .padding(.horizontal, 12)
        }
        .padding(.leading, 4)
        .padding(.vertical, 5)
        .background { ParchmentSurface(base: PaperTheme.canvas).ignoresSafeArea(edges: .bottom) }
        .overlay(alignment: .top) { PaperTheme.hairline.frame(height: pixel) }
    }
}
