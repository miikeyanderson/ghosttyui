import SwiftUI
import GhosttyKit

/// NSViewRepresentable for the editor surface
struct EditorSurfaceView: NSViewRepresentable {
    let surface: ghostty_editor_surface_t?

    func makeNSView(context: Context) -> EditorNSView {
        let view = EditorNSView()
        view.surface = surface
        return view
    }

    func updateNSView(_ nsView: EditorNSView, context: Context) {
        nsView.surface = surface
    }
}

/// NSView subclass for Metal rendering of the editor
class EditorNSView: NSView {
    var surface: ghostty_editor_surface_t? {
        didSet {
            if surface != nil {
                setupDisplayLink()
            }
        }
    }

    private var displayLink: CVDisplayLink?

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        guard let surface = surface else { return }

        // Convert NSEvent to ghostty_input_key_s and forward
        let key = convertKeyEvent(event)
        _ = ghostty_editor_surface_key(surface, key)
    }

    override func mouseDown(with event: NSEvent) {
        guard let surface = surface else { return }

        let mods = convertModifiers(event.modifierFlags)

        ghostty_editor_surface_mouse_button(
            surface,
            GHOSTTY_MOUSE_PRESS,
            GHOSTTY_MOUSE_LEFT,
            mods
        )
    }

    override func scrollWheel(with event: NSEvent) {
        guard surface != nil else { return }

        // TODO: Implement scroll wheel support
        _ = event
    }

    private func setupDisplayLink() {
        // TODO: Reuse Ghostty's display link pattern for vsync'd rendering
    }

    private func convertKeyEvent(_ event: NSEvent) -> ghostty_input_key_s {
        // TODO: Convert NSEvent to Ghostty's key input struct
        // Reuse existing conversion from Ghostty.Input.swift
        return ghostty_input_key_s()
    }

    private func convertModifiers(_ flags: NSEvent.ModifierFlags) -> ghostty_input_mods_e {
        var mods: UInt32 = 0
        if flags.contains(.control) { mods |= 1 }
        if flags.contains(.option) { mods |= 2 }
        if flags.contains(.shift) { mods |= 4 }
        if flags.contains(.command) { mods |= 8 }
        return ghostty_input_mods_e(mods)
    }
}
