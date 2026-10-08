import DustpanCore
import SwiftUI

struct RulesView: View {
    @Environment(AppState.self) private var state
    @State private var running: String?

    var body: some View {
        @Bindable var state = state
        Form {
            Section {
                ForEach($state.rules) { $rule in
                    RuleRow(rule: $rule, isRunning: running == rule.id) {
                        running = rule.id
                        Task {
                            await state.runNow(rule)
                            running = nil
                        }
                    }
                }
            } header: {
                Text("Rules")
            } footer: {
                Text("Rules run in the background while Dustpan is in the menu bar. \"When space is low\" uses the threshold from Settings. Only regenerable things start on; installers stay off because they're your files.")
                    .foregroundStyle(.secondary)
            }

            Section("Tip") {
                Label("Finder can empty old Trash items for you: Finder › Settings › Advanced › Remove items from the Trash after 30 days.",
                      systemImage: "lightbulb")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Auto Clean")
    }
}

private struct RuleRow: View {
    @Binding var rule: AutoCleanRule
    let isRunning: Bool
    let runNow: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(rule.title).lineLimit(1)
                if rule.hasDayCount {
                    let isInstallers = rule.id == AutoCleanRule.installersID
                    HStack(spacing: 4) {
                        Text(isInstallers ? "Older than \(rule.olderThanDays) days" : "No commits for \(rule.olderThanDays)+ days · build, .build, .next")
                        Stepper("", value: $rule.olderThanDays, in: isInstallers ? 7...365 : 1...60, step: isInstallers ? 7 : 1)
                            .labelsHidden()
                            .controlSize(.mini)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                if let last = rule.lastRun {
                    Text("Last run \(last.relative)").font(.caption).foregroundStyle(.secondary)
                }
            }
            .layoutPriority(1)

            Spacer(minLength: 8)

            Picker("", selection: $rule.schedule) {
                ForEach(AutoCleanRule.Schedule.allCases, id: \.self) { Text($0.rawValue) }
            }
            .labelsHidden()
            .fixedSize()
            .disabled(!rule.enabled)

            Button(action: runNow) {
                if isRunning { ProgressView().controlSize(.small) } else { Text("Run Now") }
            }
            .fixedSize()
            .disabled(isRunning)

            Toggle("", isOn: $rule.enabled)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
    }
}
