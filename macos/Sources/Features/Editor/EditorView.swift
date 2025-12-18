import SwiftUI
import GhosttyKit

/// SwiftUI view that wraps an embedded Neovim editor surface
struct EditorView: View {
    @ObservedObject var controller: EditorController
    @FocusState private var isFocused: Bool

    var body: some View {
        EditorSurfaceView(surface: controller.surface)
            .onAppear {
                controller.attach()
                isFocused = true
            }
            .onDisappear {
                controller.detach()
            }
            .focusable()
            .focused($isFocused)
    }
}
