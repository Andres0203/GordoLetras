import AppKit
import SwiftUI

@MainActor
final class LaunchSplash: ObservableObject {
    @Published private(set) var portrait: NSImage?
    @Published private(set) var isVisible = false
    private var hasStarted = false

    func showOnce(reduceMotion: Bool) async {
        guard !hasStarted else { return }
        hasStarted = true
        guard let url = Bundle.main.url(forResource: "LaunchPortrait", withExtension: "png") else { return }
        let resource = await Task.detached(priority: .userInitiated) {
            try? Data(contentsOf: url)
        }.value
        guard !Task.isCancelled, let data = resource,
              let image = NSImage(data: data) else { return }

        portrait = image
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) { isVisible = true }
        do {
            let fade = reduceMotion ? Duration.zero : .milliseconds(150)
            try await Task.sleep(for: .seconds(1) - fade)
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { isVisible = false }
            try await Task.sleep(for: fade)
        } catch {
            isVisible = false
        }
        portrait = nil
    }
}

@MainActor
struct LaunchSplashView: View {
    @ObservedObject var splash: LaunchSplash
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var buildVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        return [version, build.map { "build \($0)" }].compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        ZStack {
            if let portrait = splash.portrait {
                Color(red: 0.06, green: 0.06, blue: 0.08)
                VStack(spacing: 8) {
                    Image(nsImage: portrait)
                        .resizable()
                        .scaledToFit()
                        .accessibilityHidden(true)
                    Text("GordoLetras")
                        .font(.system(size: 34, weight: .semibold))
                    Text(buildVersion)
                        .font(.callout.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .environment(\.colorScheme, .dark)
                .foregroundStyle(.white)
            }
        }
        .opacity(splash.isVisible ? 1 : 0)
        .allowsHitTesting(false)
        .accessibilityHidden(!splash.isVisible)
        .task { await splash.showOnce(reduceMotion: reduceMotion) }
    }
}
