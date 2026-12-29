import AppKit
import SwiftUI

@main
enum Main {
    @MainActor
    static func main() {
        if CommandLine.arguments.contains("--smoke-test") {
            SmokeTest.run()
        } else if let index = CommandLine.arguments.firstIndex(of: "--capture-workspaces"),
                  CommandLine.arguments.indices.contains(index + 1) {
            WorkspaceCapture.run(to: URL(fileURLWithPath: CommandLine.arguments[index + 1], isDirectory: true))
        } else {
            if CommandLine.arguments.contains("--check-resizing") { ResizeCheck.schedule() }
            GordoLetrasApp.main()
        }
    }
}

@MainActor
struct GordoLetrasApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var launchSplash = LaunchSplash()

    var body: some Scene {
        Window("GordoLetras", id: "operator") {
            WorkspaceView(model: delegate.model, library: delegate.model.library)
                .overlay { LaunchSplashView(splash: launchSplash) }
        }
        .defaultSize(width: 1040, height: 675)
        .commands { WorkspaceCommands(model: delegate.model) }
        Window("GordoLetras — Editor de pantalla", id: "display-editor") {
            DisplayWindow(model: delegate.model, library: delegate.model.library)
        }
        .defaultSize(width: 645, height: 720)
        Window("Apariencia de GordoLetras", id: "appearance") {
            StudioAppearanceView()
        }
        .defaultSize(width: 510, height: 310)
        Window("Ayuda de GordoLetras", id: "help") { HelpView() }
            .defaultSize(width: 760, height: 560)
        // A separate window: typing here can never trigger the show shortcuts.
        Window("GordoLetras — Setlist", id: "library") {
            LibraryView(model: delegate.model.library)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private var activity: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // No App Nap, timer coalescing or display sleep while running a show.
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiated, .latencyCritical, .idleDisplaySleepDisabled],
            reason: "Sincronización LTC")
        model.launch()
    }

    func applicationWillTerminate(_ notification: Notification) { model.saveSessionLog() }

    /// Closing the operator window must never take the stage output down.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let running = model.outputStatus != .closed || model.capturing
        guard running || model.library.isDirty else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "¿Salir de GordoLetras?"
        alert.informativeText = [running ? "La salida o la captura siguen activas." : nil,
                                 model.library.isDirty ? "Hay cambios sin guardar en la biblioteca." : nil]
            .compactMap { $0 }.joined(separator: " ")
        alert.addButton(withTitle: "Cancelar")
        alert.addButton(withTitle: "Salir")
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }
}
