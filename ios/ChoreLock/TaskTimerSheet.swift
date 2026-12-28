import SwiftUI
import UIKit

struct TaskTimerSheet: View {
    let title: String
    let storageKey: String
    let onMarkDone: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.pixelLength) private var pixel
    @Environment(\.scenePhase) private var phase
    @State private var timer: FocusTimer
    @State private var now = Date()
    @State private var submitted = false

    init(title: String, choreID: Int, occurrence: String, initialMinutes: Int = 5, onMarkDone: (() -> Void)? = nil) {
        self.title = title
        self.onMarkDone = onMarkDone
        let key = "chorelock.focus.\(choreID)"
        storageKey = key
        let initial = FocusTimer(minutes: initialMinutes, occurrence: occurrence)
        _timer = State(initialValue: initial.restored(from: UserDefaults.standard.data(forKey: key), at: Date()))
    }

    private var totalSeconds: Int { timer.total }
    private var remainingSeconds: Int { timer.seconds(at: now) }
    private var isRunning: Bool { timer.deadline != nil }

    private func persist() {
        if let data = try? JSONEncoder().encode(timer) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    private func refreshClock() {
        now = Date()
        if timer.expire(at: now) {
            persist()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    private var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        return max(0, min(1, Double(totalSeconds - remainingSeconds) / Double(totalSeconds)))
    }

    private var timeString: String {
        let safeRemaining = max(0, remainingSeconds)
        return String(format: "%02d:%02d", safeRemaining / 60, safeRemaining % 60)
    }

    private var primaryLabel: String {
        if isRunning { return "Pause" }
        if remainingSeconds > 0 && remainingSeconds < totalSeconds { return "Resume" }
        return "Start"
    }

    private var statusText: String {
        isRunning ? "Focus timer running" : (remainingSeconds == 0 ? "Time's up!" : "Stay on task")
    }

    var body: some View {
        ZStack {
            ParchmentSurface(base: PaperTheme.canvas).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 20) {
                    // Recessed instrument display band
                    VStack(spacing: 12) {
                        Text("FOCUS TIMER")
                            .font(PrecisionType.eyebrow)
                            .tracking(0.8)
                            .foregroundColor(PaperTheme.muted)
                        Text(title)
                            .font(PrecisionType.rowTitle)
                            .foregroundColor(PaperTheme.ink)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                        Text(timeString)
                            .font(.system(size: 56, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundColor(PaperTheme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .accessibilityLabel("\(timeString) remaining")
                        DotMatrixMeter(
                            progress: progress,
                            rows: 3,
                            columns: 30,
                            activeColor: remainingSeconds == 0 ? PaperTheme.sage : PaperTheme.dotActive
                        )
                        .frame(maxWidth: .infinity)
                        Text(statusText)
                            .font(PrecisionType.monoSmall)
                            .foregroundColor(remainingSeconds == 0 ? PaperTheme.sage : PaperTheme.muted)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 18)
                    .frame(maxWidth: .infinity)
                    .background(PaperTheme.Stock.blue.paper)
                    .overlay(alignment: .top) { PaperTheme.hairline.frame(height: pixel) }
                    .overlay(alignment: .bottom) { PaperTheme.hairline.frame(height: pixel) }

                    if !isRunning {
                        HStack(spacing: 8) {
                            ForEach([5, 15, 30], id: \.self) { mins in
                                let active = totalSeconds == mins * 60
                                Button {
                                    timer = FocusTimer(minutes: mins, occurrence: timer.occurrence)
                                    persist()
                                } label: {
                                    Text("\(mins) MIN")
                                        .font(PrecisionType.monoReadout.weight(.bold))
                                        .tracking(0.5)
                                        .foregroundColor(active ? PaperTheme.activeBlockInk : PaperTheme.ink)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 44)
                                        .background(active ? PaperTheme.activeBlockBg : PaperTheme.card)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 4)
                                                .strokeBorder(active ? Color.clear : PaperTheme.hairline, lineWidth: pixel)
                                        )
                                        .clipShape(RoundedRectangle(cornerRadius: 4))
                                }
                                .buttonStyle(GlassPressButtonStyle())
                                .accessibilityAddTraits(active ? .isSelected : [])
                                .accessibilityLabel("Set \(mins) minutes")
                            }
                        }
                    }

                    VStack(spacing: 10) {
                        Button {
                            now = Date()
                            if isRunning { timer.pause(at: now) }
                            else { timer.start(at: now) }
                            persist()
                        } label: {
                            Text(primaryLabel.uppercased())
                                .font(PrecisionType.monoReadout.weight(.bold))
                                .tracking(0.6)
                                .foregroundColor(PaperTheme.accentInk)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(isRunning ? PaperTheme.actionFill : PaperTheme.navigationFill)
                                .cornerRadius(4)
                        }
                        .buttonStyle(GlassPressButtonStyle())
                        .accessibilityLabel(primaryLabel)

                        Button {
                            timer.reset()
                            UserDefaults.standard.removeObject(forKey: storageKey)
                        } label: {
                            Text("RESET")
                                .font(PrecisionType.monoReadout.weight(.bold))
                                .tracking(0.6)
                                .foregroundColor(PaperTheme.ink)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4)
                                        .strokeBorder(PaperTheme.hairline, lineWidth: pixel)
                                )
                        }
                        .buttonStyle(GlassPressButtonStyle())
                        .accessibilityLabel("Reset timer")

                        if onMarkDone != nil {
                            Button {
                                guard !submitted else { return }
                                submitted = true
                                timer.reset()
                                UserDefaults.standard.removeObject(forKey: storageKey)
                                UIApplication.shared.isIdleTimerDisabled = false
                                onMarkDone?()
                                dismiss()
                            } label: {
                                Text("MARK DONE")
                                    .font(PrecisionType.monoReadout.weight(.bold))
                                    .tracking(0.6)
                                    .foregroundColor(PaperTheme.accentInk)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 48)
                                    .background(PaperTheme.completionFill)
                                    .cornerRadius(4)
                            }
                            .buttonStyle(GlassPressButtonStyle())
                            .accessibilityLabel("Mark Done")
                        }
                    }
                    .padding(.top, 4)
                }
                .padding(20)
            }
        }
        .onChange(of: isRunning) { _, running in
            UIApplication.shared.isIdleTimerDisabled = running && phase == .active
        }
        .onChange(of: phase, initial: true) { _, current in
            if current == .active { refreshClock() }
            UIApplication.shared.isIdleTimerDisabled = isRunning && current == .active
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .task(id: timer.deadline) {
            while !Task.isCancelled, let deadline = timer.deadline {
                refreshClock()
                guard isRunning else { break }
                // Align the next update with a displayed second boundary.
                let left = deadline.timeIntervalSince(now)
                let delay = max(0.01, left - ceil(left) + 1)
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
        }
    }
}
