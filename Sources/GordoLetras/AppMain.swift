import AppKit
import SwiftUI

@main
enum Main {
    @MainActor
    static func main() {
        if CommandLine.arguments.contains("--smoke-test") {
            SmokeTest.run()
        } else {
            GordoLetrasApp.main()
        }
    }
}

struct GordoLetrasApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Window("GordoLetras — Diagnóstico técnico", id: "operator") {
            OperatorView(model: delegate.model)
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

    /// Closing the operator window must never take the stage output down.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard model.outputStatus != .closed || model.capturing else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "¿Salir de GordoLetras?"
        alert.informativeText = "La salida o la captura siguen activas."
        alert.addButton(withTitle: "Cancelar")
        alert.addButton(withTitle: "Salir")
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }
}
