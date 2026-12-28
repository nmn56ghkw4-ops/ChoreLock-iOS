import SwiftUI

struct OffDaySheet: View {
    @ObservedObject var api: APIClient
    @Environment(\.dismiss) private var dismiss

    @State private var isWorking = false
    @State private var localError: String?

    private var offDay: OffDayStatus {
        api.status?.offDayStatus ?? OffDayStatus()
    }

    private var isOffDayActive: Bool {
        offDay.activeToday && offDay.activeKind == "off_day"
    }

    private var isSickDayActive: Bool {
        offDay.activeToday && offDay.activeKind == "sick_day"
    }

    private var passesLine: String {
        "Off-Day Passes: \(offDay.weekUsed)/\(offDay.weekLimit) this week · \(offDay.monthUsed)/\(offDay.monthLimit) this month"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Image(systemName: "bed.double.fill")
                                .foregroundColor(PaperTheme.sage)
                            Text(passesLine)
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(PaperTheme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if isOffDayActive {
                            MetadataPill(text: "Off Day Active Today", icon: "checkmark.circle.fill", tint: PaperTheme.sage, filled: true)
                        } else if isSickDayActive {
                            MetadataPill(text: "Sick Day Active Today", icon: "cross.case.fill", tint: PaperTheme.amber, filled: true)
                        }
                        if offDay.activeToday, !offDay.nextWorkingDay.isEmpty {
                            Text("Normal extras shifted to next working day: \(offDay.nextWorkingDay)")
                                .font(.caption)
                                .foregroundColor(PaperTheme.muted)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .liquidGlassCard(cornerRadius: 16)

                    Text("Daily essentials and Urgent/Important chores stay active. Normal extras shift to the next working day.")
                        .font(.subheadline)
                        .foregroundColor(PaperTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)

                    if let localError, !localError.isEmpty {
                        Text(localError)
                            .font(.caption.weight(.semibold))
                            .foregroundColor(PaperTheme.crimson)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(PaperTheme.crimson.opacity(0.1))
                            .cornerRadius(10)
                    }

                    Button {
                        guard !isWorking else { return }
                        isWorking = true
                        localError = nil
                        Task {
                            let result: MutationResult
                            if isOffDayActive {
                                result = await api.cancelOffDay()
                            } else {
                                result = await api.takeOffDay()
                            }
                            isWorking = false
                            if case .failed(let message) = result {
                                localError = message
                            }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if isWorking { ProgressView().tint(.white) }
                            Text(isOffDayActive ? "Cancel Off Day" : "Take Today Off")
                                .font(.subheadline.bold())
                            Spacer()
                            Image(systemName: isOffDayActive ? "arrow.uturn.backward" : "moon.fill")
                        }
                        .foregroundColor(PaperTheme.accentInk)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 13)
                        .frame(maxWidth: .infinity)
                        .background(isOffDayActive ? PaperTheme.amber : PaperTheme.sage)
                        .cornerRadius(12)
                    }
                    .buttonStyle(.plain)
                    .disabled(isWorking || isSickDayActive)
                    .opacity(isSickDayActive ? 0.5 : 1)

                    Button {
                        guard !isWorking else { return }
                        isWorking = true
                        localError = nil
                        Task {
                            let result = await api.takeSickDay()
                            isWorking = false
                            if case .failed(let message) = result {
                                localError = message
                            }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "cross.case.fill")
                            Text("Take Sick Day (\(offDay.sickUsed60d)/\(offDay.sickLimit60d) in 60d)")
                                .font(.subheadline.bold())
                            Spacer()
                        }
                        .foregroundColor(PaperTheme.ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity)
                        .background(PaperTheme.elevated)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(PaperTheme.cardBorder))
                        .cornerRadius(12)
                    }
                    .buttonStyle(.plain)
                    .disabled(isWorking || isSickDayActive)
                    .opacity(isSickDayActive ? 0.5 : 1)
                }
                .padding(16)
            }
            .background(ParchmentSurface(base: PaperTheme.canvas).ignoresSafeArea())
            .navigationTitle("Off Day")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
