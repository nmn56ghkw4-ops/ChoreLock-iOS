import SwiftUI
import UIKit

enum PaperTheme {
    private static func adaptive(dark: UInt32, light: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let rgb = traits.userInterfaceStyle == .light ? light : dark
            return UIColor(
                red: CGFloat((rgb >> 16) & 0xFF) / 255,
                green: CGFloat((rgb >> 8) & 0xFF) / 255,
                blue: CGFloat(rgb & 0xFF) / 255,
                alpha: 1
            )
        })
    }

    enum Destination: String {
        case shopping = "Shopping"
        case journal = "Journal"
        case unsorted = "Unsorted"
        case calendar = "Calendar"
        case maintenance = "Maintenance"
        case recipes = "Recipes"
        case spending = "Spending"
        case documents = "Documents"

        var stock: Stock {
            switch self {
            case .shopping: return .clay
            case .journal: return .plum
            case .unsorted: return .gold
            case .calendar: return .forest
            case .maintenance: return .olive
            case .recipes: return .blue
            case .spending: return .wine
            case .documents: return .teal
            }
        }

        var tile: Color { stock.tile }
        var paper: Color { stock.paper }
        var ink: Color { stock.ink }
    }

    enum Stock {
        case clay, plum, gold, forest, olive, blue, wine, teal

        private var palette: (tile: UInt32, paper: UInt32, night: UInt32) {
            switch self {
            case .clay: return (0xA9472F, 0xF8DACE, 0x361F1D)
            case .plum: return (0x60405F, 0xEFDFEC, 0x2F2031)
            case .gold: return (0xE6A735, 0xFFE6AE, 0x352911)
            case .forest: return (0x265F49, 0xD8EBDD, 0x192F22)
            case .olive: return (0x656B34, 0xE9EBCF, 0x292F13)
            case .blue: return (0x234F70, 0xD4E8F2, 0x172C3B)
            case .wine: return (0x8D3641, 0xF4DBD9, 0x381B22)
            case .teal: return (0x215355, 0xD5E8E5, 0x162C2B)
            }
        }

        var tile: Color { PaperTheme.adaptive(dark: palette.tile, light: palette.tile) }
        var paper: Color { PaperTheme.adaptive(dark: palette.night, light: palette.paper) }
        var ink: Color { self == .gold ? Color(red: 0.12, green: 0.15, blue: 0.08) : .white }
    }

    static var canvas: Color { adaptive(dark: 0x0D0E11, light: 0xF4E9D2) }
    static var card: Color { adaptive(dark: 0x14161B, light: 0xFFF9EB) }
    static var elevated: Color { adaptive(dark: 0x1B1E24, light: 0xEADABE) }
    static var sheetSurface: Color { card }
    static var editorField: Color { adaptive(dark: 0x101216, light: 0xFFFDF5) }
    static var cardBorder: Color { adaptive(dark: 0x282B34, light: 0xCEBF9F) }
    static var hairline: Color { cardBorder }
    static var ink: Color { adaptive(dark: 0xE6E5E0, light: 0x262C24) }
    static var muted: Color { adaptive(dark: 0xA1A6B0, light: 0x575246) }
    static let shadow = Color.clear

    static var dotInactive: Color { adaptive(dark: 0x2A2D36, light: 0xD4C9B1) }
    static var dotActive: Color { adaptive(dark: 0xF1BD47, light: 0x946400) }
    static var activeBlockBg: Color { adaptive(dark: 0xE6E5E0, light: 0x204F3D) }
    static var activeBlockInk: Color { adaptive(dark: 0x0D0E11, light: 0xFFFBF0) }

    static var signalOrange: Color { adaptive(dark: 0xFF4F17, light: 0xA4442B) }
    // Solid controls use the same rich pigments in either appearance.
    static var actionFill: Color { Stock.clay.tile }
    static var completionFill: Color { Stock.forest.tile }
    static var navigationFill: Color { Stock.blue.tile }
    // Keep white labels legible while retaining brighter accent icons in Dark mode.
    static var accentFill: Color {
        switch accentKey {
        case "forest": return adaptive(dark: 0x265F49, light: 0x174F3D)
        case "sage": return adaptive(dark: 0x286044, light: 0x286044)
        case "mono", "teal": return accent
        default: return actionFill
        }
    }
    static var accentInk: Color { .white }
    static let sage = adaptive(dark: 0x32A866, light: 0x286044)
    static let goldenrod = adaptive(dark: 0xF1BD47, light: 0xE9B62F)
    static let amber = adaptive(dark: 0xD99026, light: 0x825200)
    static let crimson = adaptive(dark: 0xE0483E, light: 0xAF2923)

    static var accentKey: String {
        UserDefaults.standard.string(forKey: "chorelock_accent_theme") ?? "forest"
    }

    static var accent: Color {
        switch accentKey {
        case "forest": return adaptive(dark: 0x32A866, light: 0x174F3D)
        case "sage": return sage
        case "mono": return adaptive(dark: 0x656A74, light: 0x34373D)
        case "teal": return adaptive(dark: 0x387D7A, light: 0x286461)
        default: return signalOrange
        }
    }

    static var terracotta: Color { adaptive(dark: 0xBD8979, light: 0xA0452F) }
    static var dustyBlue: Color { adaptive(dark: 0x8DA5BA, light: 0x28577D) }
    static let lavender = adaptive(dark: 0xA39EB5, light: 0x676079)
    static var twilight: Color { adaptive(dark: 0x929BB6, light: 0x364B70) }
    static let pendingFill = muted.opacity(0.10)
    static let completeFill = sage.opacity(0.09)
    static let retroStripes: [Color] = [sage, terracotta, dustyBlue, goldenrod]

    static func configureLiquidGlassTabBar() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(canvas)
        appearance.shadowColor = UIColor(cardBorder)
        let selected = UIColor(accent)
        let normal = UIColor(muted)
        for layout in [appearance.stackedLayoutAppearance,
                       appearance.inlineLayoutAppearance,
                       appearance.compactInlineLayoutAppearance] {
            layout.normal.iconColor = normal
            layout.normal.titleTextAttributes = [.foregroundColor: normal]
            layout.selected.iconColor = selected
            layout.selected.titleTextAttributes = [.foregroundColor: selected]
        }
        let tabBar = UITabBar.appearance()
        tabBar.tintColor = selected
        tabBar.unselectedItemTintColor = normal
        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance
    }
}

// Render a seamless sheet once. Fine grain, uneven pulp and longer fibres
// use different scales so the paper stays still as the clock and scores tick.
struct ParchmentSurface: View {
    @Environment(\.colorScheme) private var scheme
    var base: Color = PaperTheme.card
    var grainOpacity: Double = 0.78

    var body: some View {
        base.overlay {
            if scheme == .light {
                Image(uiImage: Self.sheet)
                    .resizable(resizingMode: .tile)
                    .opacity(grainOpacity)
                    .accessibilityHidden(true)
            }
        }
        .allowsHitTesting(false)
    }

    private static let sheet: UIImage = {
        let side = 512
        var seed: UInt64 = 0xA371C8
        func random() -> Double {
            seed = seed &* 6364136223846793005 &+ 1
            return Double(seed >> 32) / 4294967296.0
        }
        var pulp = (0..<(side * side)).map { _ in 14 * (random() + random() - 1) }
        for (step, strength) in [(4, 12.0), (16, 8.0), (64, 9.0)] {
            let n = side / step
            let knots = (0..<(n * n)).map { _ in (random() - 0.5) * strength }
            for y in 0..<side {
                let top = y / step * n
                let bottom = (top + n) % knots.count
                let v = Double(y % step) / Double(step)
                for x in 0..<side {
                    let left = x / step
                    let right = (left + 1) % n
                    let u = Double(x % step) / Double(step)
                    let a = knots[top + left] * (1 - u) + knots[top + right] * u
                    let b = knots[bottom + left] * (1 - u) + knots[bottom + right] * u
                    pulp[y * side + x] += a * (1 - v) + b * v
                }
            }
        }
        for _ in 0..<1600 {
            let x = random() * Double(side), y = random() * Double(side)
            let angle = random() * .pi
            let length = 3 + Int(random() * 14)
            let tone = (random() - 0.58) * 38
            for i in 0..<length {
                let col = Int(x + cos(angle) * Double(i) + Double(side)) % side
                let row = Int(y + sin(angle) * Double(i)) % side
                pulp[row * side + col] += tone * sin(.pi * Double(i) / Double(length))
            }
        }
        var pixels = [UInt8]()
        pixels.reserveCapacity(side * side * 4)
        for grain in pulp {
            pixels.append(UInt8(clamping: 249 + Int(grain)))
            pixels.append(UInt8(clamping: 237 + Int(grain * 1.13)))
            pixels.append(UInt8(clamping: 212 + Int(grain * 1.35)))
            pixels.append(255)
        }
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
              let image = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return UIImage() }
        return UIImage(cgImage: image, scale: 2, orientation: .up)
    }()
}

extension View {
    func destinationPaper(_ destination: PaperTheme.Destination) -> some View {
        pagePaper(destination.stock)
    }

    func pagePaper(_ destination: PaperTheme.Stock) -> some View {
        background(ParchmentSurface(base: destination.paper, grainOpacity: 0.16).ignoresSafeArea())
            .toolbarBackground(destination.paper, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .overlay(alignment: .top) {
                destination.tile.frame(height: 5).allowsHitTesting(false)
            }
    }
}

struct RetroStripeAccent: View {
    var height: CGFloat = 5
    var width: CGFloat = 76

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(PaperTheme.retroStripes.enumerated()), id: \.offset) { _, color in
                color
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
    }
}

struct LiquidGlassBackdrop: View {
    var body: some View {
        PaperTheme.canvas.ignoresSafeArea()
    }
}

struct LiquidGlassCircleButton: View {
    let systemName: String
    var tint: Color = PaperTheme.ink
    var isActive: Bool = false
    var size: CGFloat = 40
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundColor(isActive ? PaperTheme.accentInk : tint)
                .frame(width: max(44, size), height: max(44, size))
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(isActive ? tint : PaperTheme.card)
                        .frame(width: size, height: size)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(PaperTheme.cardBorder, lineWidth: 1)
                        .frame(width: size, height: size)
                )
        }
        .buttonStyle(GlassPressButtonStyle())
    }
}

struct GlassPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .opacity(configuration.isPressed ? 0.90 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

private struct PrecisionCardSurface: ViewModifier {
    @Environment(\.pixelLength) private var pixel
    let cornerRadius: CGFloat
    let tint: Color

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: min(cornerRadius, 6), style: .continuous)
        content
            .background(PaperTheme.card, in: shape)
            .overlay(shape.strokeBorder(PaperTheme.hairline, lineWidth: pixel))
            .overlay {
                if tint != .clear {
                    shape.strokeBorder(tint, lineWidth: pixel)
                }
            }
    }
}

extension View {
    // Keep the tint argument for existing callers; a supplied tint adds an accent hairline.
    func liquidGlassCard(cornerRadius: CGFloat = 16, tint: Color = .clear) -> some View {
        modifier(PrecisionCardSurface(cornerRadius: cornerRadius, tint: tint))
    }

    func paperCard(cornerRadius: CGFloat = 16) -> some View {
        self.liquidGlassCard(cornerRadius: cornerRadius)
    }
}

/// Compact linear progress bar for Daily (100) and Weekly (850) totals
struct DailyProgressBar: View {
    let completed: Int
    let total: Int
    let targetTime: String

    var progress: Double {
        guard total > 0 else { return 0 }
        return min(1.0, max(0.0, Double(completed) / Double(total)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("Today")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(PaperTheme.muted)
                Spacer()
                HStack(spacing: 2) {
                    Text("\(completed)")
                        .font(.title3.weight(.bold))
                        .monospacedDigit()
                        .foregroundColor(PaperTheme.ink)
                    Text("/ \(total)")
                        .font(.subheadline.weight(.medium))
                        .monospacedDigit()
                        .foregroundColor(PaperTheme.muted)
                }
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(PaperTheme.elevated)
                        .frame(height: 8)
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(progress >= 1.0 ? PaperTheme.sage : PaperTheme.dotActive)
                        .frame(width: max(progress > 0 ? 10 : 0, geo.size.width * progress), height: 8)
                        .animation(.easeOut(duration: 0.25), value: progress)
                }
            }
            .frame(height: 8)
        }
    }
}

// MARK: - Unified Icon & Pill System

enum AppIconBadgeShape {
    case squircle
    case circle
}

/// Consistent tinted icon container used across Dashboard, Chores, Life, Calendar, and Sorting.
struct AppIconBadge: View {
    let systemName: String
    var tint: Color = PaperTheme.ink
    var size: CGFloat = 36
    var iconWeight: Font.Weight = .semibold
    var shape: AppIconBadgeShape = .squircle
    @Environment(\.pixelLength) private var pixel

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Color.clear)
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(PaperTheme.hairline, lineWidth: pixel)
            Image(systemName: systemName)
                .font(.system(size: size * 0.45, weight: iconWeight))
                .foregroundColor(tint)
        }
        .frame(width: size, height: size)
    }
}

/// Unified AM / Lunch / PM section and slot identity.
enum TimeSlotStyle: String, CaseIterable {
    case am = "AM"
    case lunch = "Lunch"
    case pm = "PM"

    static func from(_ raw: String) -> TimeSlotStyle {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "am", "morning": return .am
        case "lunch", "midday", "noon": return .lunch
        default: return .pm
        }
    }

    var label: String { rawValue }

    var icon: String {
        switch self {
        case .am: return "sunrise.fill"
        case .lunch: return "sun.max.fill"
        case .pm: return "moon.stars.fill"
        }
    }

    var tint: Color {
        switch self {
        case .am: return PaperTheme.dustyBlue
        case .lunch: return PaperTheme.amber
        case .pm: return PaperTheme.twilight
        }
    }

    var defaultTime: String {
        switch self {
        case .am: return "09:00"
        case .lunch: return "12:30"
        case .pm: return "18:00"
        }
    }
}

/// Crisp, consistent capsule pill for points, schedules, interval recency, and status tags.
struct MetadataPill: View {
    let text: String
    var icon: String? = nil
    var tint: Color = PaperTheme.muted
    var filled: Bool = false

    var body: some View {
        HStack(spacing: 4) {
            if let icon, !icon.isEmpty {
                Image(systemName: icon)
                    .font(.caption2.weight(.semibold))
            }
            Text(text)
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
        }
        .foregroundColor(filled ? PaperTheme.accentInk : tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(filled ? tint : tint.opacity(0.13))
        .overlay(
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .stroke(filled ? Color.clear : tint.opacity(0.24), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}
