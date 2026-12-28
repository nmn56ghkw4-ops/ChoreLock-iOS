import Foundation
import SwiftUI

struct Momentum30GridView: View {
    let momentum: Momentum30?
    var dotSize: CGFloat = 7
    var spacing: CGFloat = 4
    var columns: Int = 10
    var showCaption: Bool = true

    private var days: [MomentumDay] {
        momentum?.days ?? []
    }

    private var earnedText: String {
        let earned = momentum?.earnedDots ?? 0
        if earned == floor(earned) {
            return String(format: "%.0f", earned)
        }
        return String(format: "%.1f", earned)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LazyVGrid(
                columns: Array(repeating: GridItem(.fixed(dotSize), spacing: spacing), count: max(1, columns)),
                alignment: .leading,
                spacing: spacing
            ) {
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    dot(for: day.status)
                        .frame(width: dotSize, height: dotSize)
                        .accessibilityLabel("\(day.date) \(day.status) \(day.score100)/100")
                }
                if days.count < 30 {
                    ForEach(0..<(30 - days.count), id: \.self) { _ in
                        Circle()
                            .fill(PaperTheme.dotInactive.opacity(0.55))
                            .frame(width: dotSize, height: dotSize)
                    }
                }
            }
            if showCaption {
                Text("\(earnedText) / \(momentum?.targetDots ?? 22) dots")
                    .font(.caption2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundColor(PaperTheme.muted)
                    .lineLimit(1)
            }
        }
    }

    @ViewBuilder
    private func dot(for status: String) -> some View {
        let key = status.lowercased()
        if key == "full" {
            Circle().fill(PaperTheme.terracotta)
        } else if key == "partial" {
            Circle().fill(PaperTheme.sage.opacity(0.5))
        } else if key == "off_day" || key == "sick" {
            Circle()
                .fill(PaperTheme.amber.opacity(0.14))
                .overlay(Circle().stroke(PaperTheme.amber.opacity(0.65), lineWidth: 1))
        } else {
            Circle().fill(PaperTheme.muted.opacity(0.32))
        }
    }
}
