import AppKit
import CoreGraphics

@main
struct CheckAppLaunch {
    @MainActor
    static func main() async throws {
        guard CommandLine.arguments.count == 2 else {
            throw LaunchFailure(description: "Usage: check-app-launch path/to/GordoLetras.app")
        }
        let bundle = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        for mode in ["Live", "Edit"] {
            try await check(bundle, mode: mode)
        }
    }

    @MainActor
    private static func check(_ bundle: URL, mode: String) async throws {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.arguments = ["-workspaceMode", mode]
        let application = try await NSWorkspace.shared.openApplication(at: bundle, configuration: configuration)
        defer { if !application.isTerminated { application.forceTerminate() } }

        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(20)
        var firstVisible: ContinuousClock.Instant?
        while clock.now < deadline {
            guard !application.isTerminated else {
                throw LaunchFailure(description: "GordoLetras quit during normal startup in \(mode)")
            }
            if hasOperatorWindow(pid: application.processIdentifier) {
                let since = firstVisible ?? clock.now
                firstVisible = since
                if clock.now - since >= .seconds(6) {
                    print("Normal startup: \(mode) window visible for six seconds")
                    return
                }
            } else {
                firstVisible = nil
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw LaunchFailure(description: "No stable operator window appeared in \(mode)")
    }

    private static func hasOperatorWindow(pid: pid_t) -> Bool {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.contains { window in
            guard window[kCGWindowOwnerPID as String] as? Int == Int(pid),
                  window[kCGWindowLayer as String] as? Int == 0,
                  let bounds = window[kCGWindowBounds as String] as? [String: CGFloat] else { return false }
            return (bounds["Width"] ?? 0) >= 550 && (bounds["Height"] ?? 0) >= 400
        }
    }

    private struct LaunchFailure: Error, CustomStringConvertible {
        let description: String
    }
}
