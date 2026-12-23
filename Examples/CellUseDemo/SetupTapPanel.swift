import SwiftUI
struct SetupTapPanel: View {
    let running: Bool
    let passed: Bool
    let challenge: String
    let status: String
    let target: ProbeTargetControl
    let activated: () -> Void
    let retry: () -> Void
    let finish: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ProbeTargetButton(control: target, activated: passed, usesBloom: true, onActivate: activated)
                    .frame(width: 148, height: 148)
                    .overlay(alignment: .bottomTrailing) {
                        if passed {
                            Image(systemName: "checkmark.circle.fill").font(.system(size:42))
                                .symbolRenderingMode(.palette).foregroundStyle(.white,.green)
                                .allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                Text(running ? "Testing screen and touch" : passed ? "Test passed" : "Tap not verified")
                    .font(.title.bold())
                Text(running ? "Keep your iPhone upright. SkyPhone reads the code and taps the logo automatically."
                     : passed ? "SkyPhone read the screen and tapped the logo on this iPhone." : status)
                    .foregroundStyle(.secondary)
                if running {
                    Text(challenge).font(.system(size:30,weight:.bold,design:.monospaced))
                        .lineLimit(1).minimumScaleFactor(0.5).padding(14)
                        .background(.background, in: RoundedRectangle(cornerRadius:16))
                }
            }.padding(24).padding(.top,36)
        }
        .safeAreaInset(edge:.bottom) {
            VStack(spacing:12) {
                Text(running ? "This test stays on your iPhone." : passed
                     ? "Starting a session shares your microphone and entire screen, including visible notifications, with OpenAI."
                     : "You can retry later in Settings → Test phone control.")
                    .font(.footnote).foregroundStyle(.secondary)
                if running { ProgressView().frame(height:56) }
                else {
                    Button(action: passed ? finish : retry) {
                        Text(passed ? "Start session" : "Try again").font(.headline)
                            .frame(maxWidth:.infinity,minHeight:56).foregroundStyle(.white)
                            .background(Color(red:0.14,green:0.35,blue:0.88),in:RoundedRectangle(cornerRadius:20))
                    }
                    if !passed { Button("Continue anyway",action:finish).frame(minHeight:44) }
                }
            }.padding(.horizontal,24).padding(.vertical,12)
        }
        .multilineTextAlignment(.center)
        .background(LinearGradient(colors:[.cyan.opacity(0.12),.blue.opacity(0.06),.clear],startPoint:.top,endPoint:.bottom).ignoresSafeArea())
        .navigationTitle("Phone setup").navigationBarTitleDisplayMode(.inline)
    }
}
