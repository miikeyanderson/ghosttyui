import SwiftUI
import GhosttyKit

/// Controller managing the editor surface lifecycle
class EditorController: ObservableObject {
    @Published var isFocused: Bool = false

    private(set) var surface: ghostty_editor_surface_t?
    private let app: ghostty_app_t
    private let config: EditorConfig

    struct EditorConfig {
        var workingDirectory: String?
        var fileToOpen: String?
    }

    init(app: ghostty_app_t, config: EditorConfig = EditorConfig()) {
        self.app = app
        self.config = config
    }

    func attach() {
        // Create editor surface via C API
        var editorConfig = ghostty_editor_config_s(
            width: 800,
            height: 600,
            working_directory: config.workingDirectory,
            file_to_open: config.fileToOpen
        )

        surface = ghostty_editor_surface_new(app, &editorConfig)
    }

    func detach() {
        if let surface = surface {
            ghostty_editor_surface_free(surface)
            self.surface = nil
        }
    }

    func openFile(_ path: String) {
        guard let surface = surface else { return }
        ghostty_editor_open_file(surface, path)
    }

    func openDirectory(_ path: String) {
        guard let surface = surface else { return }
        ghostty_editor_open_directory(surface, path)
    }

    func executeCommand(_ command: String) {
        guard let surface = surface else { return }
        ghostty_editor_command(surface, command)
    }
}
