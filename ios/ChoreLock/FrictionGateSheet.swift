import SwiftUI

struct FrictionGateSheet: View {
    @ObservedObject var api: APIClient
    let onGoDoChore: (Int?) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var prompt: FrictionPromptResponse?
    @State private var loading = true
    @State private var loadError: String?
    @State private var answerText = ""
    @State private var notice: String?
    @State private var submitting = false
    @State private var cooldownDeadline: Date?

    private var cooldownRemaining: Int {
        guard let cooldownDeadline else { return 0 }
        return max(0, Int(cooldownDeadline.timeIntervalSince(Date())))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if loading {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Checking friction step…")
                                .font(.subheadline)
                                .foregroundColor(PaperTheme.muted)
                        }
                        .padding(.vertical, 30)
                        .frame(maxWidth: .infinity, alignment: .center)
                    } else if let loadError, prompt == nil {
                        Text(loadError)
                            .font(.subheadline)
                            .foregroundColor(PaperTheme.crimson)
                        Button("Retry") { Task { await loadPrompt() } }
                            .buttonStyle(.borderedProminent)
                            .tint(PaperTheme.sage)
                    } else if let prompt {
                        promptContent(prompt)
                    } else {
                        Text("No friction step is active right now.")
                            .font(.subheadline)
                            .foregroundColor(PaperTheme.muted)
                        Button("Go Do Chore") {
                            onGoDoChore(nil)
                            dismiss()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(PaperTheme.sage)
                    }
                }
                .padding(16)
            }
            .background(ParchmentSurface(base: PaperTheme.canvas).ignoresSafeArea())
            .navigationTitle("Friction Step")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .task {
            await loadPrompt()
        }
    }

    @ViewBuilder
    private func promptContent(_ prompt: FrictionPromptResponse) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(PaperTheme.crimson)
                Text(prompt.tier.uppercased())
                    .font(.caption.weight(.bold))
                    .foregroundColor(PaperTheme.crimson)
                Spacer()
                if let score = prompt.dailyScore100 {
                    Text("Today \(score)/100")
                        .font(.caption.weight(.bold))
                        .monospacedDigit()
                        .foregroundColor(PaperTheme.ink)
                }
            }
            if let title = prompt.choreTitle, !title.isEmpty {
                Text(title)
                    .font(.title3.bold())
                    .foregroundColor(PaperTheme.ink)
                if let dueTime = prompt.dueTime, !dueTime.isEmpty {
                    Text("Overdue daily essential · \(dueTime)")
                        .font(.caption)
                        .foregroundColor(PaperTheme.muted)
                } else {
                    Text("Overdue daily essential")
                        .font(.caption)
                        .foregroundColor(PaperTheme.muted)
                }
            }
            Text("Passes used today: \(prompt.passesToday)/\(prompt.maxPassesBeforeCooldown)")
                .font(.caption)
                .foregroundColor(PaperTheme.muted)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .liquidGlassCard(cornerRadius: 16)

        if cooldownRemaining > 0 {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let remaining = cooldownDeadline.map { max(0, Int($0.timeIntervalSince(context.date))) } ?? 0
                VStack(alignment: .leading, spacing: 8) {
                    Text("Cooling down")
                        .font(.headline)
                        .foregroundColor(PaperTheme.ink)
                    Text(String(format: "%02d:%02d remaining", remaining / 60, remaining % 60))
                        .font(.system(size: 30, weight: .bold, design: .monospaced))
                        .foregroundColor(PaperTheme.amber)
                    Text("Finish a daily essential to clear the friction step.")
                        .font(.caption)
                        .foregroundColor(PaperTheme.muted)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .liquidGlassCard(cornerRadius: 16)
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("Solve to pass")
                    .font(.headline)
                    .foregroundColor(PaperTheme.ink)
                Text(prompt.mathQuestion)
                    .font(.title3.weight(.semibold))
                    .foregroundColor(PaperTheme.ink)
                TextField("Your answer", text: $answerText)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                if let notice, !notice.isEmpty {
                    Text(notice)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(PaperTheme.crimson)
                }
                Button {
                    submitAnswer(prompt)
                } label: {
                    HStack(spacing: 8) {
                        if submitting { ProgressView().tint(.white) }
                        Text("Pass")
                            .font(.subheadline.bold())
                    }
                    .foregroundColor(PaperTheme.accentInk)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(PaperTheme.sage)
                    .cornerRadius(12)
                }
                .buttonStyle(.plain)
                .disabled(submitting || answerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .liquidGlassCard(cornerRadius: 16)
        }

        Button {
            Task {
                _ = await api.resolveFriction(action: "dismiss", appName: "ChoreLock")
                onGoDoChore(prompt.choreId)
                dismiss()
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "camera.fill")
                Text("Go Do Chore")
                    .font(.subheadline.bold())
                Spacer()
            }
            .foregroundColor(PaperTheme.accentInk)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(PaperTheme.actionFill)
            .cornerRadius(12)
        }
        .buttonStyle(.plain)
    }

    private func loadPrompt() async {
        loading = true
        loadError = nil
        let fetched = await api.fetchFrictionPrompt()
        prompt = fetched
        if let fetched {
            if fetched.cooldownSeconds > 0 {
                cooldownDeadline = Date().addingTimeInterval(TimeInterval(fetched.cooldownSeconds))
            } else {
                cooldownDeadline = nil
            }
        } else {
            loadError = "Could not load the friction prompt. Check your connection and try again."
        }
        loading = false
    }

    private func submitAnswer(_ prompt: FrictionPromptResponse) {
        let trimmed = answerText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let answer = Int(trimmed) else {
            notice = "Enter a number."
            return
        }
        guard answer == prompt.mathAnswer else {
            notice = "Not quite — try again."
            answerText = ""
            return
        }
        submitting = true
        notice = nil
        Task {
            let friction = await api.resolveFriction(action: "pass", appName: "ChoreLock")
            submitting = false
            if let friction {
                if friction.cooldownSeconds > 0 {
                    cooldownDeadline = Date().addingTimeInterval(TimeInterval(friction.cooldownSeconds))
                    notice = "Pass recorded. Cooldown started."
                } else {
                    dismiss()
                }
            } else {
                notice = api.errorMessage ?? "Could not record pass."
            }
        }
    }
}
