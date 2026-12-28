import AppKit
import GordoCore
import SwiftUI

/// Uses the HDMI compositor at preview scale. The preview does not create a
/// display link, record timing measurements or affect the external window.
struct ProgramPreview: NSViewRepresentable {
    let state: RenderState
    let appearance: DisplayAppearance
    let clockAppearance: ClockAppearance
    let clockText: String
    let standbyImage: CGImage?
    let showTimecode: Bool

    final class Coordinator {
        var lastKey: String?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> OutputView {
        let view = OutputView()
        view.flushImmediately = false
        return view
    }

    func updateNSView(_ view: OutputView, context: Context) {
        let key = state.outputKey(includingTimecode: showTimecode)
        let settings = appearance.reservingSecondarySpace(
            state.showsAdjacentPhrases && (!state.previousText.isEmpty || !state.nextText.isEmpty)
        )
        let redraw = key != context.coordinator.lastKey || view.displayAppearance != settings
            || view.showTimecode != showTimecode || view.clockAppearance != clockAppearance
        if view.displayAppearance != settings { view.displayAppearance = settings }
        if view.showTimecode != showTimecode { view.showTimecode = showTimecode }
        if view.clockAppearance != clockAppearance { view.clockAppearance = clockAppearance }
        if view.clockText != clockText { view.clockText = clockText }
        if view.standbyImage !== standbyImage { view.standbyImage = standbyImage }
        if redraw {
            context.coordinator.lastKey = key
            view.apply(state)
        }
    }
}
