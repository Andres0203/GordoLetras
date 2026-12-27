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
            OperatorView(model: delegate.model, library: delegate.model.library)
        }
        // A separate window: typing here can never trigger the show shortcuts.
        Window("GordoLetras — Biblioteca", id: "library") {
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
