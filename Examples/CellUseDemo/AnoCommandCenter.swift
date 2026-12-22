import SwiftUI
import UserNotifications
import UniformTypeIdentifiers
import UIKit

/// Personal, local-first tools. No command in this view starts phone capture,
/// requests an OpenAI session, or sends a message to another app.
@MainActor
struct AnoCommandCenter: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var command = ""
    @State private var commandResult = ""
    @AppStorage("ano.focus.deadline") private var deadline: Double = 0
    @State private var duration = 25
    @State private var notice = ""
    @State private var starting = false
    private static let notificationID = "anophone.focus.complete"

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Try: start 25 minute timer", text: $command)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                    Button { runLocalCommand() } label: { Label("Run local command", systemImage: "arrow.right.circle.fill") }
                        .disabled(command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if !commandResult.isEmpty { Text(commandResult).font(.footnote).foregroundStyle(.secondary) }
                } header: { Text("Type a command") } footer: {
                    Text("Commands can start or stop the focus timer or open your four workspace links. They never initiate voice or screen sharing.")
                }
                Section {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let left = AnoFocusClock.remaining(deadline: deadline, now: context.date.timeIntervalSince1970)
                        VStack(alignment: .leading, spacing: 12) {
                            Label("Focus timer", systemImage: "timer")
                                .font(.headline)
                            Text(AnoFocusClock.label(seconds: left))
                                .font(.system(.largeTitle, design: .monospaced).weight(.semibold))
                                .contentTransition(.numericText())
                                .accessibilityLabel("Time remaining: \(left / 60) minutes, \(left % 60) seconds")
                            if left == 0 {
                                Picker("Minutes", selection: $duration) {
                                    ForEach([15, 25, 45], id: \.self) { value in
                                        Text("\(value) min").tag(value)
                                    }
                                }.pickerStyle(.segmented)
                                Button {
                                    Task { await startFocus() }
                                } label: {
                                    Label("Start focus", systemImage: "play.fill")
                                }.buttonStyle(.borderedProminent).disabled(starting)
                            } else {
                                Button("Stop timer", role: .destructive) {
                                    stopFocus()
                                }.buttonStyle(.bordered)
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    if !notice.isEmpty {
                        Text(notice).font(.footnote).foregroundStyle(.secondary)
                    }
                } header: { Text("Get focused") } footer: {
                    Text("The timer is stored on this phone and works without a SkyDive account. Notification permission is requested only when you start it.")
                }

                Section("Your workspace") {
                    ForEach(AnoRoutine.links) { item in
                        if let url = URL(string: item.value) {
                            Link(destination: url) {
                                Label(item.title, systemImage: item.symbol)
                            }
                        }
                    }
                }

                Section {
                    ForEach(AnoRoutine.voicePrompts) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            Label(item.title, systemImage: item.symbol).font(.headline)
                            Text(item.value).font(.subheadline).foregroundStyle(.secondary)
                            Button("Copy voice instruction") {
                                UIPasteboard.general.setItems(
                                    [[UTType.utf8PlainText.identifier: item.value]],
                                    options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)]
                                )
                                notice = "Copied locally for 2 minutes. Start a voice session separately and say the instruction yourself."
                            }.buttonStyle(.bordered)
                        }
                        .padding(.vertical, 4)
                    }
                } header: { Text("Voice routines") } footer: {
                    Text("Review each instruction first. The dashboard does not send prompts or start screen sharing.")
                }
            }
            .navigationTitle("AnoPhone")
            .navigationBarTitleDisplayMode(.large)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func runLocalCommand() {
        guard let action = AnoLocalCommand.parse(command) else {
            commandResult = "Try: open AWS, open portfolio, start 25 minute timer, or stop timer."
            return
        }
        switch action {
        case .startFocus(let minutes):
            if AnoFocusClock.remaining(deadline: deadline, now: Date().timeIntervalSince1970) > 0 {
                commandResult = "A timer is already running. Stop it before starting a new one."
                return
            }
            duration = minutes
            commandResult = "Starting a \(minutes)-minute focus timer."
            Task { await startFocus() }
        case .stopFocus:
            stopFocus()
            commandResult = "Focus timer stopped."
        case .openLink(let id):
            guard let item = AnoRoutine.links.first(where: { $0.id == id }), let url = URL(string: item.value) else { return }
            commandResult = "Opening \(item.title)."
            openURL(url)
        }
        command = ""
    }

    private func startFocus() async {
        guard !starting else { return }
        starting = true
        defer { starting = false }
        let interval = TimeInterval(duration * 60)
        let expected = Date().timeIntervalSince1970 + interval
        deadline = expected
        notice = "Focus timer running."
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        do {
            let allowed = try await center.requestAuthorization(options: [.alert, .sound])
            guard deadline == expected else { return }
            guard allowed else {
                notice = "Timer running. Notifications are off, so no background alert will appear."
                return
            }
            let remaining = expected - Date().timeIntervalSince1970
            guard remaining > 0 else { return }
            let content = UNMutableNotificationContent()
            content.title = "Focus session complete"
            content.body = "Take a short break or begin another session."
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, remaining), repeats: false)
            try await center.add(UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: trigger))
            if deadline != expected { center.removePendingNotificationRequests(withIdentifiers: [Self.notificationID]) }
            else { notice = "Timer running. You'll get an alert when it ends." }
        } catch {
            if deadline == expected { notice = "Timer running. Notifications couldn't be scheduled." }
        }
    }

    private func stopFocus() {
        deadline = 0
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        notice = "Focus timer stopped."
    }
}
