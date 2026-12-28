import SwiftUI

// MARK: - Ask ChoreLock Sheet (Voice Dictation + Editable Multi-Step Plan Approval)

struct AskChoreLockSheet: View {
    @ObservedObject var api: APIClient
    let context: AssistantContext?
    @Environment(\.dismiss) private var dismiss

    @State private var promptText: String = ""
    @State private var isPlanning: Bool = false
    @State private var isUpdatingPlan: Bool = false
    @State private var isExecuting: Bool = false
    @State private var plan: AssistantPlanResponse? = nil
    @State private var executionId: String? = nil
    @State private var executedSummary: String? = nil
    @State private var appliedItems: [String] = []
    @State private var errorMsg: String? = nil
    @State private var expandedStepId: String? = nil
    @State private var executionRequestId: String = UUID().uuidString
    @FocusState private var promptFocused: Bool

    private var starterChips: [String] {
        if let ctx = context, ctx.kind == "shopping_item" {
            return [
                "Not at H-E-B — add \(ctx.label) to Kroger and remind me 5 mins after leaving H-E-B",
                "Make a chore to get \(ctx.label) from Aldi tomorrow and remind me",
                "Add \(ctx.label) to Costco too"
            ]
        }
        if let ctx = context, ctx.kind == "chore" || ctx.kind == "life" {
            return [
                "Add several reminders for \(ctx.label) — annoy me about it",
                "Remind me about \(ctx.label) 5 mins after I get home",
                "Move \(ctx.label) to tomorrow morning"
            ]
        }
        return [
            "HEB doesn't have cheese or frozen pizza — add them to Kroger and remind me 5 mins after leaving HEB",
            "I need the tires rotated on my Tesla. Add to chores and annoy me about it.",
            "Remind me to take out recycling tonight at 7 PM"
        ]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if let ctx = context, ctx.kind != "global" {
                            HStack(spacing: 8) {
                                Image(systemName: "link.circle.fill")
                                    .foregroundColor(PaperTheme.accent)
                                Text("About: \(ctx.label)")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(PaperTheme.ink)
                                    .lineLimit(1)
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(PaperTheme.card)
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(PaperTheme.cardBorder))
                            .cornerRadius(12)
                        }

                        // Composer box (recessed hairline hardware)
                        VStack(alignment: .leading, spacing: 10) {
                            TextField("Ask ChoreLock…", text: $promptText, axis: .vertical)
                                .lineLimit(2...6)
                                .focused($promptFocused)
                                .padding(12)
                                .background(PaperTheme.elevated)
                                .foregroundColor(PaperTheme.ink)
                                .overlay(RoundedRectangle(cornerRadius: 4).stroke(PaperTheme.hairline, lineWidth: 1))
                                .cornerRadius(4)

                            HStack {
                                Spacer()
                                let canPlan = !promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isPlanning
                                Button {
                                    Task { await runPlan() }
                                } label: {
                                    if isPlanning {
                                        ProgressView().tint(PaperTheme.accentInk)
                                            .frame(width: 112, height: 34)
                                    } else {
                                        Text(plan == nil ? "PREVIEW PLAN" : "RE-PLAN")
                                            .font(PrecisionType.monoSmall.weight(.bold))
                                            .tracking(0.6)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 9)
                                    }
                                }
                                .background(canPlan ? (plan == nil ? PaperTheme.signalOrange : PaperTheme.activeBlockBg) : PaperTheme.elevated)
                                .foregroundColor(canPlan ? (plan == nil ? PaperTheme.accentInk : PaperTheme.activeBlockInk) : PaperTheme.muted)
                                .cornerRadius(4)
                                .disabled(!canPlan)
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(14)
                        .background(PaperTheme.card)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(PaperTheme.hairline, lineWidth: 1))
                        .cornerRadius(4)

                        if plan == nil && executedSummary == nil {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("EXAMPLES")
                                    .font(.caption2.weight(.bold))
                                    .foregroundColor(PaperTheme.muted)
                                ForEach(starterChips, id: \.self) { ex in
                                    Button {
                                        promptText = ex
                                    } label: {
                                        HStack(alignment: .top, spacing: 8) {
                                            Image(systemName: "quote.opening")
                                                .font(.caption2)
                                                .foregroundColor(PaperTheme.accent)
                                                .padding(.top, 2)
                                            Text(ex)
                                                .font(.caption)
                                                .foregroundColor(PaperTheme.ink)
                                                .multilineTextAlignment(.leading)
                                            Spacer()
                                        }
                                        .padding(10)
                                        .background(PaperTheme.card.opacity(0.8))
                                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(PaperTheme.cardBorder))
                                        .cornerRadius(12)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        if let err = errorMsg {
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(PaperTheme.crimson)
                                Text(err)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(PaperTheme.ink)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(PaperTheme.crimson.opacity(0.16))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(PaperTheme.crimson.opacity(0.5)))
                            .cornerRadius(12)
                        }

                        if let doneMsg = executedSummary {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 8) {
                                    Image(systemName: "checkmark.seal.fill")
                                        .font(.title3)
                                        .foregroundColor(PaperTheme.sage)
                                    Text(doneMsg)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(PaperTheme.ink)
                                }
                                if !appliedItems.isEmpty {
                                    VStack(alignment: .leading, spacing: 4) {
                                        ForEach(Array(appliedItems.enumerated()), id: \.offset) { _, item in
                                            HStack(alignment: .top, spacing: 6) {
                                                Text("•")
                                                    .font(.caption.weight(.bold))
                                                Text(item)
                                                    .font(.caption)
                                                    .fixedSize(horizontal: false, vertical: true)
                                            }
                                            .foregroundColor(PaperTheme.muted)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                HStack(spacing: 10) {
                                    if let exId = executionId {
                                        Button {
                                            Task { await runUndo(exId) }
                                        } label: {
                                            Label("Undo Changes", systemImage: "arrow.uturn.backward")
                                                .font(.caption.weight(.bold))
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 8)
                                                .background(PaperTheme.elevated)
                                                .foregroundColor(PaperTheme.ink)
                                                .cornerRadius(10)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    Spacer()
                                }
                            }
                            .padding(14)
                            .background(PaperTheme.card)
                            .overlay(RoundedRectangle(cornerRadius: 16).stroke(PaperTheme.sage.opacity(0.6)))
                            .cornerRadius(16)
                        }

                        if let currentPlan = plan {
                            planReviewSection(currentPlan)
                        }
                    }
                    .padding()
                }

                // Pinned Approve / Cancel Footer when a draft plan has enabled steps
                if let currentPlan = plan {
                    let enabledCount = currentPlan.steps.filter(\.enabled).count
                    if enabledCount > 0 {
                        VStack(spacing: 0) {
                            PaperTheme.hairline.frame(height: 1)
                            HStack(spacing: 10) {
                                Button {
                                    Task { await runExecute(currentPlan) }
                                } label: {
                                    if isExecuting {
                                        ProgressView().tint(PaperTheme.accentInk)
                                            .frame(maxWidth: .infinity)
                                            .frame(height: 46)
                                    } else {
                                        Text("APPROVE ALL (\(enabledCount))")
                                            .font(PrecisionType.monoReadout.weight(.bold))
                                            .tracking(0.6)
                                            .foregroundColor(PaperTheme.accentInk)
                                            .frame(maxWidth: .infinity)
                                            .frame(height: 46)
                                    }
                                }
                                .background(currentPlan.canExecute && !isUpdatingPlan ? PaperTheme.signalOrange : PaperTheme.elevated)
                                .cornerRadius(4)
                                .disabled(!currentPlan.canExecute || isUpdatingPlan || isExecuting)
                                .buttonStyle(.plain)

                                Button("CANCEL") {
                                    plan = nil
                                    dismiss()
                                }
                                .font(PrecisionType.monoReadout.weight(.bold))
                                .tracking(0.6)
                                .foregroundColor(PaperTheme.ink)
                                .frame(width: 104, height: 46)
                                .background(PaperTheme.card)
                                .overlay(RoundedRectangle(cornerRadius: 4).stroke(PaperTheme.hairline, lineWidth: 1))
                                .cornerRadius(4)
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                        }
                        .background(PaperTheme.card)
                    }
                }
            }
            .pagePaper(.blue)
            .navigationTitle("Ask ChoreLock")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                    promptFocused = true
                }
            }
        }
    }

    @ViewBuilder
    private func planReviewSection(_ currentPlan: AssistantPlanResponse) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(currentPlan.title)
                    .font(.headline)
                    .foregroundColor(PaperTheme.ink)
                Spacer()
                if isUpdatingPlan {
                    ProgressView().scaleEffect(0.8)
                }
            }

            if let note = currentPlan.assistantNote, !note.isEmpty {
                Text(note)
                    .font(.caption)
                    .foregroundColor(PaperTheme.muted)
            }

            if let unresolved = currentPlan.unresolved, !unresolved.isEmpty {
                ForEach(unresolved) { item in
                    HStack(spacing: 8) {
                        Image(systemName: "location.slash.fill")
                            .foregroundColor(PaperTheme.amber)
                        Text(item.reason)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(PaperTheme.ink)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PaperTheme.amber.opacity(0.15))
                    .cornerRadius(10)
                }
            }

            ForEach(currentPlan.steps) { step in
                AssistantStepCard(
                    step: step,
                    isExpanded: expandedStepId == step.id,
                    savedLocations: api.status?.locations ?? [],
                    onToggleExpand: {
                        withAnimation(.easeOut(duration: 0.16)) {
                            expandedStepId = (expandedStepId == step.id) ? nil : step.id
                        }
                    },
                    onToggleEnabled: { newVal in
                        Task { await applyStepEdit(stepId: step.id, enabled: newVal, set: nil, remove: false) }
                    },
                    onPatchFields: { fields in
                        Task { await applyStepEdit(stepId: step.id, enabled: nil, set: fields, remove: false) }
                    },
                    onRemove: {
                        Task { await applyStepEdit(stepId: step.id, enabled: nil, set: nil, remove: true) }
                    }
                )
            }
        }
    }

    private func runPlan() async {
        let txt = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !txt.isEmpty else { return }
        promptFocused = false
        isPlanning = true
        errorMsg = nil
        executedSummary = nil
        executionId = nil
        appliedItems = []
        executionRequestId = UUID().uuidString
        let (res, err) = await api.createAssistantPlan(text: txt, context: context)
        isPlanning = false
        if let res {
            plan = res
            expandedStepId = res.unresolved?.first?.stepId
        } else {
            errorMsg = err ?? "Could not build plan."
        }
    }

    private func applyStepEdit(stepId: String, enabled: Bool?, set: [String: Any]?, remove: Bool) async {
        guard let current = plan else { return }
        isUpdatingPlan = true
        errorMsg = nil
        var edit: [String: Any] = ["step_id": stepId]
        if let enabled { edit["enabled"] = enabled }
        if let set { edit["set"] = set }
        if remove { edit["remove"] = true }
        let (res, err) = await api.editAssistantPlan(
            planId: current.planId,
            revision: current.revision,
            signature: current.signature,
            edits: [edit]
        )
        isUpdatingPlan = false
        if let res {
            plan = res
        } else {
            errorMsg = err ?? "Could not update step."
        }
    }

    private func runExecute(_ currentPlan: AssistantPlanResponse) async {
        isExecuting = true
        errorMsg = nil
        let enabledSummaries = currentPlan.steps.filter(\.enabled).map(\.summary)
        let (res, err) = await api.executeAssistantPlan(
            planId: currentPlan.planId,
            revision: currentPlan.revision,
            signature: currentPlan.signature,
            clientRequestId: executionRequestId
        )
        isExecuting = false
        if let res {
            let count = res.results?.count ?? currentPlan.steps.filter(\.enabled).count
            executionId = res.executionId
            appliedItems = enabledSummaries
            executedSummary = "Applied \(count) change\(count == 1 ? "" : "s")."
            plan = nil
        } else {
            errorMsg = err ?? "Could not apply changes."
        }
    }

    private func runUndo(_ execId: String) async {
        let result = await api.undoAssistantExecution(execId)
        if result.ok {
            let skipped = result.skippedConflicts
            executedSummary = skipped > 0
                ? "Undone (\(skipped) item\(skipped == 1 ? "" : "s") skipped because they changed afterward)."
                : "Changes undone."
            executionId = nil
            appliedItems = []
        }
    }
}

// MARK: - Single Expandable Editable Step Card

private struct AssistantStepCard: View {
    let step: AssistantStep
    let isExpanded: Bool
    let savedLocations: [SavedLocation]
    let onToggleExpand: () -> Void
    let onToggleEnabled: (Bool) -> Void
    let onPatchFields: ([String: Any]) -> Void
    let onRemove: () -> Void

    @State private var draftText: String = ""
    @State private var draftQty: String = ""
    @State private var draftDate: String = ""
    @State private var draftPriority: String = "normal"
    @State private var draftPreset: String = "annoy"
    @State private var draftDelay: Int = 5
    @State private var draftGeoEvent: String = "exit"
    @State private var draftStopOnComplete: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                PrecisionCheckbox(
                    checked: step.enabled,
                    size: 20,
                    accessibilityText: "Toggle \(step.summary)"
                ) {
                    onToggleEnabled(!step.enabled)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(step.summary)
                        .font(PrecisionType.rowTitle)
                        .foregroundColor(step.enabled ? PaperTheme.ink : PaperTheme.muted)
                        .strikethrough(!step.enabled)
                    if let sub = step.subtitle, !sub.isEmpty {
                        Text(sub.uppercased())
                            .font(PrecisionType.eyebrow)
                            .foregroundColor(PaperTheme.muted)
                    }
                    if let reason = step.disabledReason, !reason.isEmpty {
                        Text(reason.uppercased())
                            .font(PrecisionType.eyebrow)
                            .foregroundColor(PaperTheme.amber)
                    }
                    if let warns = step.warnings, !warns.isEmpty {
                        ForEach(warns, id: \.self) { w in
                            Text(w)
                                .font(.caption2.weight(.semibold))
                                .foregroundColor(PaperTheme.amber)
                        }
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture(perform: onToggleExpand)

                Spacer(minLength: 4)

                Button(action: onToggleExpand) {
                    Image(systemName: isExpanded ? "chevron.up" : "pencil")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(PaperTheme.muted)
                        .padding(8)
                }
                .buttonStyle(.plain)
            }

            if isExpanded {
                PaperTheme.hairline.frame(height: 1)
                stepEditorFields
                    .onAppear { syncDraftFromStep() }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(PaperTheme.card)
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(isExpanded ? PaperTheme.ink : PaperTheme.hairline, lineWidth: 1))
        .cornerRadius(4)
    }

    @ViewBuilder
    private var stepEditorFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            if step.type == "shopping.list.ensure" || step.type == "shopping.item.put" {
                TextField("Name", text: $draftText)
                    .textFieldStyle(.roundedBorder)
                if step.type == "shopping.item.put" {
                    TextField("Quantity (optional)", text: $draftQty)
                        .textFieldStyle(.roundedBorder)
                }
                editorFooter {
                    var patch: [String: Any] = ["name": draftText]
                    if step.type == "shopping.item.put" { patch["quantity"] = draftQty }
                    onPatchFields(patch)
                }
            } else if step.type == "chore.put" || step.type == "life.put" {
                TextField("Title", text: $draftText)
                    .textFieldStyle(.roundedBorder)
                TextField("Date (YYYY-MM-DD, optional)", text: $draftDate)
                    .textFieldStyle(.roundedBorder)
                Picker("Priority", selection: $draftPriority) {
                    Text("Urgent").tag("urgent")
                    Text("Important").tag("important")
                    Text("Normal").tag("normal")
                }
                .pickerStyle(.segmented)
                editorFooter {
                    var patch: [String: Any] = ["title": draftText, "priority": draftPriority]
                    if step.type == "life.put" {
                        patch["due_date"] = draftDate
                    } else if !draftDate.isEmpty {
                        patch["schedule.mode"] = "once"
                        patch["schedule.day"] = draftDate
                    }
                    onPatchFields(patch)
                }
            } else if step.type == "reminder.put" {
                TextField("Reminder message", text: $draftText)
                    .textFieldStyle(.roundedBorder)
                if step.args?.trigger?.kind == "location" {
                    Picker("Trigger", selection: $draftGeoEvent) {
                        Text("After leaving").tag("exit")
                        Text("On arriving").tag("entry")
                    }
                    .pickerStyle(.segmented)

                    HStack {
                        Text("Delay: \(draftDelay) min")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(PaperTheme.ink)
                        Spacer()
                        Stepper("", value: $draftDelay, in: 0...120, step: 5)
                            .labelsHidden()
                    }

                    if !savedLocations.isEmpty {
                        Text("Location")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(PaperTheme.muted)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(savedLocations) { loc in
                                    Button(loc.name) {
                                        onPatchFields([
                                            "message": draftText,
                                            "trigger.event": draftGeoEvent,
                                            "trigger.delay_minutes": draftDelay,
                                            "trigger.location": ["kind": "location", "id": loc.id],
                                            "trigger.location_name": loc.name,
                                        ])
                                    }
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(step.args?.trigger?.locationName == loc.name ? PaperTheme.accentFill : PaperTheme.elevated)
                                    .foregroundColor(step.args?.trigger?.locationName == loc.name ? PaperTheme.accentInk : PaperTheme.ink)
                                    .cornerRadius(12)
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    editorFooter {
                        onPatchFields([
                            "message": draftText,
                            "trigger.event": draftGeoEvent,
                            "trigger.delay_minutes": draftDelay,
                        ])
                    }
                } else {
                    Picker("Cadence", selection: $draftPreset) {
                        Text("Gentle (1×/day)").tag("gentle")
                        Text("Persistent (2×)").tag("persistent")
                        Text("Annoy me (3×)").tag("annoy")
                    }
                    .pickerStyle(.segmented)
                    Toggle("Stop when completed", isOn: $draftStopOnComplete)
                        .font(.caption)
                    editorFooter {
                        let times: [String] = draftPreset == "annoy" ? ["09:00", "13:00", "18:00"] : (draftPreset == "persistent" ? ["09:00", "17:00"] : ["10:00"])
                        let maxOcc = draftPreset == "annoy" ? 21 : (draftPreset == "persistent" ? 14 : 7)
                        onPatchFields([
                            "message": draftText,
                            "preset": draftPreset,
                            "repeat": ["frequency": "daily", "interval": 1, "times": times, "weekdays": [0, 1, 2, 3, 4, 5, 6]],
                            "stop": ["on_completion": draftStopOnComplete, "max_occurrences": maxOcc],
                        ])
                    }
                }
            } else {
                TextField("Title", text: $draftText)
                    .textFieldStyle(.roundedBorder)
                editorFooter {
                    onPatchFields(["title": draftText])
                }
            }
        }
    }

    private func editorFooter(onApply: @escaping () -> Void) -> some View {
        HStack {
            Button(role: .destructive, action: onRemove) {
                Label("Remove", systemImage: "trash")
                    .font(.caption.weight(.semibold))
            }
            Spacer()
            Button("Update Step", action: onApply)
                .font(.caption.weight(.bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(PaperTheme.accentFill)
                .foregroundColor(PaperTheme.accentInk)
                .cornerRadius(10)
                .buttonStyle(.plain)
        }
    }

    private func syncDraftFromStep() {
        let a = step.args
        draftText = a?.title ?? a?.name ?? a?.message ?? ""
        draftQty = a?.quantity ?? ""
        draftDate = a?.dueDate ?? a?.schedule?.day ?? ""
        draftPriority = a?.priority ?? "normal"
        draftPreset = (a?.preset?.isEmpty == false ? a?.preset : nil) ?? "annoy"
        draftDelay = a?.trigger?.delayMinutes ?? 5
        draftGeoEvent = a?.trigger?.event ?? "exit"
        draftStopOnComplete = a?.stop?.onCompletion ?? true
    }
}
