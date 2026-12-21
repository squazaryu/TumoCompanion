import SwiftUI

private struct OnboardStep {
    let icon: String
    let title: String
    let body: String
}

/// First-run guide. Paged steps covering pairing, App Bridge, Sber, AI Radar.
struct OnboardingView: View {
    var onDone: () -> Void
    @State private var page = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let steps: [OnboardStep] = [
        .init(icon: "dot.radiowaves.left.and.right",
              title: "Connect your Flipper",
              body: "Open Home and choose your Flipper from Nearby at the top. If needed, tap Refresh connection. Wait for Ready before opening files."),
        .init(icon: "antenna.radiowaves.left.and.right",
              title: "Enable App Bridge",
              body: "On the Flipper: Settings → Bluetooth → App Bridge. This powers the Sber relay, AI Radar push and ARF offload."),
        .init(icon: "power",
              title: "Sber relay (optional)",
              body: "Open Home → Tools → Relay, or Home → Relay if pinned. Tap the gear, log in with Sber and enter your relay’s device ID."),
        .init(icon: "chart.bar.xaxis",
              title: "AI Radar",
              body: "Run the AI Radar Bridge app on your Mac. The phone finds it automatically on your network — leave the bridge URL empty."),
        .init(icon: "externaldrive.badge.timemachine",
              title: "Backup & Remotes",
              body: "On Home, open Backup to save selected folders from your SD card to your iPhone. Files and Remotes are also on Home. Look in Tools for shortcuts that aren’t pinned.")
    ]

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                ForEach(steps.indices, id: \.self) { index in
                    let step = steps[index]
                    GeometryReader { proxy in
                        ScrollView {
                            VStack(spacing: 18) {
                                Image(systemName: step.icon)
                                    .font(.system(size: 52)).foregroundStyle(Theme.accent)
                                    .accessibilityHidden(true)
                                Text(step.title)
                                    .font(.title2.bold())
                                    .accessibilityAddTraits(.isHeader)
                                Text(step.body)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 480)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 16)
                            .frame(maxWidth: .infinity, minHeight: max(0, proxy.size.height - 48))
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        .padding(.bottom, 48)
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { actions }
                VStack(spacing: 4) { actions }
            }
            .frame(maxWidth: 480)
            .padding()
        }
    }

    @ViewBuilder private var actions: some View {
        Button(action: onDone) {
            Text("Skip").frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
        .foregroundStyle(.primary)
        .accessibilityLabel("Skip introduction")
        Button {
            if page < steps.count - 1 {
                withAnimation(reduceMotion ? nil : .default) { page += 1 }
            } else {
                onDone()
            }
        } label: {
            Text(page < steps.count - 1 ? "Next" : "Get started")
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
    }
}
