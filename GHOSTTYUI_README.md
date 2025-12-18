# GhosttyUI - Ghostty + Neovim Hybrid Terminal/IDE

This is a fork of [Ghostty](https://github.com/ghostty-org/ghostty) that adds embedded Neovim support, creating a hybrid terminal emulator and IDE.

## Overview

GhosttyUI extends Ghostty by adding a new "Editor" surface type that embeds a Neovim instance via its `--embed` mode and msgpack-rpc UI protocol. This enables seamless switching between terminal panes and editor panes within the same application, all while reusing Ghostty's GPU-accelerated renderer for consistent performance and appearance.

## Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                        macOS App (Swift)                         │
│  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────┐  │
│  │  TerminalView   │  │  TerminalView   │  │   EditorView    │  │
│  │   (Surface)     │  │   (Surface)     │  │ (EditorSurface) │  │
│  └────────┬────────┘  └────────┬────────┘  └────────┬────────┘  │
└───────────┼────────────────────┼────────────────────┼───────────┘
            │                    │                    │
┌───────────▼────────────────────▼────────────────────▼───────────┐
│                         libghostty                               │
│  ┌─────────────────────────────────────────────────────────────┐│
│  │                     Renderer (Metal/OpenGL)                  ││
│  │  - Cell grid rendering (shared between Terminal & Editor)   ││
│  │  - Font rendering, highlights, cursor                       ││
│  └─────────────────────────────────────────────────────────────┘│
│  ┌─────────────────┐              ┌─────────────────────────────┐│
│  │    Surface      │              │       EditorSurface         ││
│  │  - PTY I/O      │              │  - Neovim process mgmt      ││
│  │  - Terminal     │              │  - msgpack-rpc client       ││
│  │    emulation    │              │  - UI event → grid updates  ││
│  └─────────────────┘              └─────────────────────────────┘│
└─────────────────────────────────────────────────────────────────┘
            │                                    │
            ▼                                    ▼
      ┌──────────┐                    ┌───────────────────┐
      │   PTY    │                    │  nvim --embed     │
      │  (bash)  │                    │  (msgpack-rpc)    │
      └──────────┘                    └───────────────────┘
```

## Scaffold Status

This repository contains a **complete scaffold** of the GhosttyUI implementation. All core files have been created with working code templates, but the integration is not yet complete.

### ✅ Completed

1. **Zig Source Files** (`src/editor/`)
   - `NeovimProcess.zig` - Neovim process spawning and lifecycle management
   - `MsgpackRpc.zig` - MessagePack-RPC client for Neovim communication
   - `UIProtocol.zig` - Neovim UI event parsing (grid_line, cursor, highlights, etc.)
   - `Grid.zig` - Editor grid state management
   - `InputTranslator.zig` - Ghostty key events → Neovim input notation
   - `Editor.zig` - Main editor surface module

2. **C API** (`include/ghostty.h`)
   - `ghostty_editor_surface_t` opaque type
   - `ghostty_editor_config_s` configuration struct
   - Complete API for creating, managing, and destroying editor surfaces
   - Input forwarding functions (key, mouse)

3. **macOS Swift Integration** (`macos/Sources/`)
   - `Features/Editor/EditorView.swift` - SwiftUI wrapper for editor
   - `Features/Editor/EditorController.swift` - Editor lifecycle management
   - `Ghostty/EditorSurfaceView.swift` - NSView subclass for Metal rendering

4. **Build System** (`build.zig.zon`)
   - Added `zig-msgpack` dependency for MessagePack-RPC implementation

### 🚧 Remaining Work

1. **Build Integration**
   - Add editor module to `src/build/main.zig` SharedDeps
   - Wire up zig-msgpack dependency in build system
   - Update `src/main_c.zig` to export editor C API functions
   - Fix placeholder hash in `build.zig.zon` for zig-msgpack

2. **Renderer Bridge**
   - Implement `Grid.toRendererCells()` to convert Neovim grid to Ghostty cell format
   - Bridge highlight attributes from Neovim to Ghostty renderer
   - Implement cursor rendering with mode-aware shapes

3. **Xcode Project Integration**
   - Add Swift files to Xcode project
   - Create editor surface factory in macOS app
   - Add keybindings for creating editor panes (e.g., Ctrl+Shift+E)
   - Integrate with split tree for tab/split management

4. **Configuration**
   - Add editor config options to `src/config/Config.zig`
   - Add editor actions to `src/input/Binding.zig`
   - Create default keybindings in config

5. **Testing**
   - Test Neovim process spawning and RPC communication
   - Test UI event parsing and grid updates
   - Test input forwarding (keyboard and mouse)
   - Test resize handling

## Implementation Phases

### Phase 1: Core Infrastructure (MVP)
**Goal:** Get a single embedded Neovim pane working with basic text display.

**Tasks:**
- [ ] Fix zig-msgpack dependency hash in `build.zig.zon`
  ```bash
  zig build
  # Copy the hash error and update build.zig.zon
  ```
- [ ] Add msgpack module to `src/build/main.zig` SharedDeps
  ```zig
  const msgpack_dep = b.dependency("zig-msgpack", .{
      .target = target,
      .optimize = optimize,
  });
  // Add to module imports
  ```
- [ ] Create C API exports in `src/main_c.zig`
  ```zig
  export fn ghostty_editor_surface_new(
      app: *App,
      config: *const EditorConfig,
  ) ?*Editor {
      const editor = Editor.init(...) catch return null;
      return editor;
  }
  // ... implement other exports
  ```
- [ ] Test basic Neovim embedding:
  ```bash
  zig build
  # Should compile without errors
  ```

### Phase 2: Rendering Integration
**Goal:** Display Neovim UI with proper highlighting and cursor.

**Tasks:**
- [ ] Implement `Grid.toRendererCells()` bridge
- [ ] Map Neovim RGB highlights to Ghostty cell attributes
- [ ] Implement mode-aware cursor rendering (block/horizontal/vertical)
- [ ] Handle scroll events efficiently
- [ ] Test with various colorschemes

### Phase 3: macOS Integration
**Goal:** Create editor panes from macOS app.

**Tasks:**
- [ ] Add Swift files to Xcode project
- [ ] Create `EditorSurfaceFactory` in macOS app
- [ ] Wire up "New Editor" action in menu/keybinding
- [ ] Integrate with `SplitTree` for split management
- [ ] Test editor tab creation and switching

### Phase 4: Polish
**Goal:** Production-ready editor experience.

**Tasks:**
- [ ] Full input translation (all function keys, modifiers)
- [ ] Clipboard integration (`+` and `*` registers)
- [ ] File opening from terminal (e.g., click file path)
- [ ] Session persistence (save/restore Neovim state)
- [ ] Configuration options (nvim path, args, keybindings)

## Next Steps After Scaffold

Once the basic integration is working, consider these enhancements:

1. **File Tree Integration**
   - Use Neovim's nvim-tree or similar plugin
   - Communicate file selection via RPC
   - Sync with terminal working directory

2. **LSP Status Display**
   - Expose LSP diagnostics in Ghostty's status bar
   - Show LSP progress notifications
   - Quick-jump to diagnostics

3. **Multi-Grid Support**
   - Enable `ext_multigrid` for floating windows
   - Render Neovim splits as native splits
   - Support popup menus and command-line UI

4. **Custom UI Elements**
   - Externalize popupmenu with native macOS rendering
   - Externalize cmdline for better UX
   - Native file picker integration

5. **Performance Optimization**
   - Batch redraw events before flush
   - Optimize grid scroll operations
   - Profile and optimize RPC round-trips

## Building

**Prerequisites:**
- Zig 0.14.0+
- Neovim 0.10.0+ installed and in PATH
- macOS (for macOS build) or Linux

**Build Commands:**
```bash
# Update zig-msgpack hash (first build will fail with correct hash)
zig build
# Copy the hash from error message and update build.zig.zon

# Build GhosttyUI
zig build

# Run (after completing integration work)
zig build run
```

## File Structure

```
ghosttyui/
├── src/
│   └── editor/                  # NEW: Editor module
│       ├── Editor.zig           # Main editor surface
│       ├── NeovimProcess.zig    # Process management
│       ├── MsgpackRpc.zig       # msgpack-rpc client
│       ├── UIProtocol.zig       # Neovim UI events
│       ├── Grid.zig             # Grid state
│       └── InputTranslator.zig  # Input translation
├── include/
│   └── ghostty.h                # C API (with editor additions)
├── macos/Sources/
│   ├── Features/Editor/         # NEW: Editor features
│   │   ├── EditorView.swift
│   │   └── EditorController.swift
│   └── Ghostty/
│       └── EditorSurfaceView.swift  # NEW: Editor NSView
├── build.zig                    # Build script
└── build.zig.zon                # Dependencies (with zig-msgpack)
```

## Technical Details

### Neovim Embedding

GhosttyUI uses Neovim's `--embed` mode and msgpack-rpc UI protocol:

1. **Process Spawning:** `nvim --embed` launches Neovim with stdin/stdout as msgpack-rpc channel
2. **UI Attachment:** `nvim_ui_attach(width, height, options)` activates UI events
3. **Event Processing:** Neovim sends `redraw` notifications with grid updates
4. **Input Forwarding:** `nvim_input(keys)` and `nvim_input_mouse(...)` send user input

**Key UI Events:**
- `grid_line` - Update screen line content
- `grid_cursor_goto` - Set cursor position
- `hl_attr_define` - Define highlight attributes
- `mode_change` - Editor mode change (normal, insert, etc.)
- `flush` - Render complete frame

### Rendering Strategy

GhosttyUI reuses Ghostty's cell grid renderer:

1. **Neovim Grid → Editor Grid:** Parse `grid_line` events into `Grid.Cell` structs
2. **Editor Grid → Renderer Cells:** Convert to Ghostty's `renderer_cell.Cell` format
3. **GPU Rendering:** Reuse Metal/OpenGL renderer (same as terminal)

This ensures:
- **Visual Consistency:** Editor and terminal look identical
- **Performance:** GPU-accelerated rendering for both
- **Font Consistency:** Shared `font.SharedGrid` instance

### Threading Model

- **Main Thread:** UI, input handling, rendering
- **IO Thread:** Reads Neovim msgpack-rpc events asynchronously
- **Atomic Signaling:** `needs_render` flag signals main thread to redraw

Similar to Ghostty's existing `termio` pattern.

## Challenges and Solutions

| Challenge | Solution |
|-----------|----------|
| **Two rendering sources** | Editor uses same Grid → Renderer pipeline as Terminal. `Grid.toRendererCells()` bridges formats. |
| **Threading model** | Dedicated I/O thread reads Neovim events. Atomic flags signal renderer. |
| **Resize coordination** | 1) Update Grid size 2) `nvim_ui_try_resize` 3) Neovim sends `grid_resize` + redraw 4) Render on `flush` |
| **Input interception** | Editor surfaces mark key events as consumed unless they bubble (e.g., Ctrl+Shift+E to switch) |
| **Font consistency** | Both surfaces share same `font.SharedGrid` - Neovim cells render identically to terminal |
| **Clipboard integration** | Reuse Ghostty's clipboard callbacks. Register Neovim's `+` and `*` with system clipboard |

## Contributing

This is an experimental fork exploring Neovim embedding in Ghostty. If you'd like to help complete the integration:

1. **Pick a Phase:** Start with Phase 1 tasks
2. **Test Thoroughly:** Ensure each component works before moving on
3. **Document Changes:** Update this README with implementation notes
4. **Share Learnings:** Document any discoveries or challenges

## License

GhosttyUI is a fork of Ghostty and maintains Ghostty's original license (MIT).

## Credits

- **Ghostty:** [mitchellh/ghostty](https://github.com/ghostty-org/ghostty) - The amazing terminal emulator this is based on
- **Neovim:** [neovim/neovim](https://github.com/neovim/neovim) - The extensible text editor
- **zig-msgpack:** [ziglibs/zig-msgpack](https://github.com/ziglibs/zig-msgpack) - MessagePack implementation for Zig

## References

- [Neovim UI Architecture](https://neovim.io/doc/user/api.html)
- [Neovim UI Protocol](https://neovim.io/doc/user/ui.html)
- [Ghostty Embedding API](https://github.com/ghostty-org/ghostty/tree/main/include)
- [Neovide Architecture](https://github.com/neovide/neovide) - Reference Neovim GUI implementation
