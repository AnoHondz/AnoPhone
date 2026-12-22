import SwiftUI

/// One request per visible screen. Dismissal, backgrounding and caller
/// cancellation all preserve the current connection.
@MainActor @Observable
final class VPNChoice {
    private(set) var presented = false
    @ObservationIgnored private var answer: AsyncStream<Bool>.Continuation?

    func confirm() async -> Bool {
        guard !presented, !Task.isCancelled else { return false }
        let (stream, sink) = AsyncStream<Bool>.makeStream()
        answer = sink
        presented = true
        SkyPhoneAnalytics.vpnChoice("shown")
        defer {
            answer = nil
            presented = false
            sink.finish()
        }
        for await allow in stream {
            guard !Task.isCancelled else { return false }
            SkyPhoneAnalytics.vpnChoice(allow ? "switch" : "keep")
            return allow
        }
        return false
    }

    func resolve(_ allow: Bool) {
        answer?.yield(allow)
        answer?.finish()
        answer = nil
    }
}

extension View {
    func vpnChoice(_ choice: VPNChoice, offerDownload: Bool = false) -> some View {
        modifier(VPNChoicePresenter(choice: choice, offerDownload: offerDownload))
    }
}

private struct VPNChoicePresenter: ViewModifier {
    let choice: VPNChoice
    let offerDownload: Bool
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: Binding(get: { choice.presented }, set: { shown in
                if !shown { choice.resolve(false) }
            })) {
                VPNChoiceSheet(offerDownload: offerDownload) { allow in
                    choice.resolve(allow && phase == .active)
                }
                    .presentationDetents([.fraction(0.65), .large])
                    .presentationDragIndicator(.visible)
            }
            .onChange(of: phase) { _, next in
                if next == .background { choice.resolve(false) }
            }
            .onDisappear { choice.resolve(false) }
    }
}

struct VPNChoiceSheet: View {
    let offerDownload: Bool
    let finish: (Bool) -> Void
    @State private var cached = false
    @State private var showingHelp = false
    @State private var downloading = false
    @State private var failed = false
    @Environment(\.scenePhase) private var phase

    private var needsFiles: Bool { offerDownload && !cached }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if showingHelp {
                    Button("Back") { showingHelp = false }
                        .accessibilityIdentifier("vpnChoiceBack")
                        .frame(minHeight: 44)
                    Text("Using your own VPN")
                        .font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Text("SkyPhone checks your VPN automatically. If you see this prompt, it couldn’t connect to this device through your VPN.")
                    Text("Shadowrocket").font(.headline)
                    Text("In Shadowrocket, open Settings and scroll to Misc. Turn on Include Routes 10.7.0.1/32 if available. Reconnect Shadowrocket, then return to SkyPhone and retry setup.")
                    Text("Other VPNs").font(.headline)
                    Text("Ask your provider or IT team if your VPN can route 10.7.0.1 back to this device. If you need your VPN for ChatGPT or work, cancel instead of switching.")
                } else {
                    Text("Connect to SkyPhone VPN")
                        .font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    if downloading {
                        ProgressView("Downloading and checking setup files…")
                        Text("Your current VPN stays on until the files are ready.")
                    } else {
                        Text("SkyPhone couldn’t verify that your current VPN supports phone control. Switching may disconnect your current VPN and interrupt access to ChatGPT or work.")
                        if failed {
                            Text("The download failed. Your VPN hasn’t changed. Try again or switch now and download the files during setup.")
                                .font(.subheadline)
                        } else if needsFiles {
                            Text("Before switching, SkyPhone will download up to 21 MB of setup files from GitHub or jsDelivr.")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        Button {
                            if needsFiles { downloading = true }
                            else { finish(true) }
                        } label: {
                            Text(failed ? "Retry download" : "Connect and continue")
                                .frame(maxWidth: .infinity)
                        }.buttonStyle(.borderedProminent).controlSize(.large)
                        if failed {
                            Button("Switch and download later") { finish(true) }
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                    }
                }
                Button("Cancel", role: .cancel) { finish(false) }
                    .accessibilityIdentifier("vpnChoiceCancel")
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(.primary)
                if !downloading && !showingHelp {
                    Button("I need my current VPN") { showingHelp = true }
                        .font(.subheadline).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }.padding(24)
        }
        .task {
            if offerDownload { cached = await DDIPrefetch.isCached() }
        }
        .task(id: downloading) {
            guard downloading else { return }
            SkyPhoneAnalytics.prefetch("started")
            do {
                try await DDIPrefetch.fetch()
                try Task.checkCancellation()
                SkyPhoneAnalytics.prefetch("verified")
                finish(phase == .active)
            } catch {
                guard !Task.isCancelled else { return }
                SkyPhoneAnalytics.prefetch("failed")
                failed = true
                downloading = false
            }
        }
    }
}
