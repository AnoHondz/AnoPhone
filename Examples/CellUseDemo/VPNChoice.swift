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
                    .presentationDetents(offerDownload ? [.large] : [.medium, .large])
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
    @State private var downloadFirst = true
    @State private var downloading = false
    @State private var failed = false
    @Environment(\.scenePhase) private var phase

    private var needsFiles: Bool { offerDownload && !cached }
    private var switchTitle: String {
        if !needsFiles || !downloadFirst { return "Use SkyPhone VPN" }
        return failed ? "Retry download & switch" : "Download & switch VPN"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Switch to SkyPhone VPN?")
                    .font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Text("SkyPhone couldn’t verify phone control through your current connection. Switching may disconnect another VPN and interrupt work or ChatGPT.")
                DisclosureGroup("Can I use my existing VPN?") {
                    Text("SkyPhone checks automatically. Your VPN must route control traffic back to this device. Allowing local network access alone may not be enough. If you need your VPN, keep it on and try again after checking with your provider or IT team.")
                        .font(.subheadline).foregroundStyle(.secondary).padding(.top, 8)
                }
                if downloading {
                    ProgressView("Downloading and checking setup files…")
                    Text("Your current VPN stays on during the download.")
                        .font(.footnote).foregroundStyle(.secondary)
                } else if needsFiles {
                    Toggle("Download setup files first", isOn: $downloadFirst)
                    Text("Save 21 MB from GitHub or jsDelivr while your current VPN is on. You’ll approve device preparation separately.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if failed {
                        Text("Download failed. Your VPN is unchanged. Retry or turn off the download to continue without the files.")
                            .font(.callout)
                    }
                }
                Button { finish(false) } label: {
                    Text("Keep my VPN").frame(maxWidth: .infinity)
                }.buttonStyle(.borderedProminent).controlSize(.large)
                if !downloading {
                    Button {
                        if needsFiles && downloadFirst { downloading = true }
                        else { finish(true) }
                    } label: {
                        Text(switchTitle).frame(maxWidth: .infinity)
                    }.buttonStyle(.bordered).controlSize(.large)
                }
                Text("Keeping your VPN pauses phone control. You can retry anytime.")
                    .font(.footnote).foregroundStyle(.secondary)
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
