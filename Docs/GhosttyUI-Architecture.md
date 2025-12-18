# GhosttyUI: Native macOS IDE with Embedded Neovim

## 1. Overview

**GhosttyUI** is a fork of [Ghostty](https://github.com/ghostty-org/ghostty) that transforms the terminal emulator into a full-featured native macOS IDE with embedded Neovim support.

### Vision

- 🚀 **Native macOS Performance**: No Electron bloat—pure Swift/SwiftUI + AppKit UI with Zig core
- 🖥️ **Ghostty as Component**: Reuse Ghostty's blazing-fast GPU-accelerated terminal as an embeddable view
- ✏️ **Neovim Integration**: Embed Neovim via `--embed` mode for powerful code editing
- 🎨 **Modular Layout**: Split-view architecture (VS Code-inspired, Nova-level polish)
- ⚡ **GPU Rendering**: Consistent Metal/OpenGL rendering for both terminal and editor surfaces

### Current Status

✅ **Phase 1 Complete**: Core infrastructure scaffold
- ✅ Zig editor module (`src/editor/`) with 6 core files
- ✅ C API exports for Swift interop
- ✅ Swift UI integration (EditorView, EditorController, EditorSurfaceView)
- ✅ Build system configured with msgpack-rpc dependency
- ✅ Compiles cleanly on macOS (arm64 + x86_64)

🚧 **Phase 2 In Progress**: Neovim process spawning and RPC communication

🔜 **Phase 3 Planned**: Split-view UI layout and editor rendering

---

## 2. High-Level Architecture

```mermaid
flowchart TD
    A[🖥️ macOS App<br/>Swift/SwiftUI] --> B[📱 Main Window<br/>NSSplitViewController]
    B --> C[📂 Left Sidebar<br/>File Explorer + Terminal]
    B --> D[✏️ Main Editor Area<br/>Neovim Surface]
    B --> E[📊 Bottom Panel<br/>Terminal/REPL/Output]

    C --> F[🖥️ Ghostty Terminal<br/>libghostty]
    D --> G[⚡ EditorSurface<br/>Neovim Embedded]
    E --> F

    F --> H[🎨 Metal Renderer<br/>GPU Accelerated]
    G --> H

    H --> I[📟 Grid Cells<br/>Shared Format]

    style A fill:#e1f5ff,stroke:#0288d1
    style G fill:#fff3e0,stroke:#f57c00
    style F fill:#f3e5f5,stroke:#7b1fa2
    style H fill:#e8f5e9,stroke:#388e3c
```

### Key Insight

Both **Terminal** (Ghostty) and **Editor** (Neovim) surfaces render through the **same GPU pipeline**, ensuring consistent performance and appearance.

---

## 3. Core Components

### 3.1 Component Hierarchy

```mermaid
graph LR
    subgraph macOS App Layer
        A[AppDelegate.swift] --> B[TerminalController.swift]
        A --> C[EditorController.swift]
    end

    subgraph Swift UI Layer
        B --> D[SurfaceView<br/>Terminal]
        C --> E[EditorSurfaceView<br/>Editor]
    end

    subgraph C API Bridge
        D --> F[ghostty_surface_t]
        E --> G[ghostty_editor_surface_t]
    end

    subgraph Zig Core libghostty
        F --> H[Surface.zig<br/>PTY Terminal]
        G --> I[Editor.zig<br/>Neovim Embed]

        I --> J[NeovimProcess.zig]
        I --> K[MsgpackRpc.zig]
        I --> L[UIProtocol.zig]
        I --> M[Grid.zig]
        I --> N[InputTranslator.zig]

        H --> O[renderer.zig]
        I --> O
    end

    J -.->|stdin/stdout| P[nvim --embed<br/>subprocess]

    style A fill:#e3f2fd
    style E fill:#fff3e0
    style I fill:#ffebee
    style O fill:#e8f5e9
```

### 3.2 Key Files

| Component | File | Responsibility |
|-----------|------|----------------|
| **Zig Core** | | |
| Main Editor | `src/editor/Editor.zig` | Orchestrates Neovim lifecycle, rendering, I/O |
| Process Mgmt | `src/editor/NeovimProcess.zig` | Spawns/manages `nvim --embed` subprocess |
| RPC Client | `src/editor/MsgpackRpc.zig` | MessagePack-RPC over stdin/stdout |
| UI Events | `src/editor/UIProtocol.zig` | Parses Neovim redraw events |
| Grid State | `src/editor/Grid.zig` | Editor cell grid (maps to renderer) |
| Input | `src/editor/InputTranslator.zig` | Key/mouse → Neovim notation |
| C API | `src/main_c.zig` | Exports editor functions for Swift |
| **Swift UI** | | |
| View Wrapper | `macos/Sources/EditorSurfaceView.swift` | NSView for Metal rendering |
| SwiftUI View | `macos/Sources/Features/Editor/EditorView.swift` | SwiftUI wrapper |
| Controller | `macos/Sources/Features/Editor/EditorController.swift` | Lifecycle management |
| **Build** | | |
| Dependencies | `build.zig.zon` | Adds `zigcc/zig-msgpack` |
| Integration | `src/build/SharedDeps.zig` | Links msgpack into build |

---

## 4. Neovim Embedding Architecture

### 4.1 Process Communication Flow

```mermaid
sequenceDiagram
    participant Swift as EditorController<br/>(Swift)
    participant CAPI as C API<br/>main_c.zig
    participant Editor as Editor.zig<br/>(Zig)
    participant RPC as MsgpackRpc.zig
    participant Nvim as nvim --embed<br/>(subprocess)
    participant Grid as Grid.zig
    participant Renderer as Metal Renderer

    Swift->>CAPI: ghostty_editor_surface_new()
    CAPI->>Editor: Editor.init()
    Editor->>Nvim: spawn("nvim", "--embed")
    Editor->>RPC: MsgpackRpc.init(stdin, stdout)
    Editor->>RPC: call("nvim_ui_attach", cols, rows)
    RPC->>Nvim: [msgpack request]

    Note over Editor,Nvim: I/O Thread Loop

    loop Redraw Events
        Nvim->>RPC: [notification: "redraw"]
        RPC->>Editor: readNotification()
        Editor->>Grid: updateLine(grid_line)
        Editor->>Grid: cursor_goto()
        Editor->>Grid: hl_attr_define()
    end

    Nvim->>RPC: [notification: "flush"]
    RPC->>Editor: handleRedraw(flush)
    Editor->>Renderer: syncCells(grid.cells)
    Renderer->>Swift: Display updated frame

    Note over Swift,Renderer: User Input
    Swift->>CAPI: ghostty_editor_surface_key(surface, key)
    CAPI->>Editor: handleKeyInput(key, mods)
    Editor->>RPC: notify("nvim_input", "<C-w>h")
    RPC->>Nvim: [msgpack notification]
```

### 4.2 Neovim UI Protocol

GhosttyUI uses Neovim's official UI protocol over MessagePack-RPC:

**Key Events Handled:**
- `grid_line` - Cell text updates
- `grid_cursor_goto` - Cursor position
- `hl_attr_define` - Highlight definitions (colors, bold, italic)
- `grid_resize` - Grid size changes
- `grid_scroll` - Scroll region optimization
- `mode_change` - Normal/Insert/Visual mode
- `flush` - Render frame now

**Implementation:** `src/editor/UIProtocol.zig` (Lines 1-300+)

---

## 5. Main Logic Flow

### 5.1 Editor Initialization

```mermaid
flowchart TD
    Start([User Opens Editor]) --> A{Check nvim<br/>installed?}
    A -->|❌ No| Error[Show Error:<br/>'Neovim not found']
    A -->|✅ Yes| B[Create NSWindow]

    B --> C[Allocate Editor struct]
    C --> D[Spawn nvim --embed<br/>NeovimProcess.zig]
    D --> E[Init MsgpackRpc<br/>over stdin/stdout]

    E --> F[Attach UI<br/>nvim_ui_attach]
    F --> G[Create Grid<br/>Grid.init cols×rows]

    G --> H[Start I/O Thread<br/>for reading events]
    H --> I[Setup Renderer<br/>Metal/OpenGL]

    I --> J{Working dir<br/>specified?}
    J -->|Yes| K[Send :cd command]
    J -->|No| L[Use default]

    K --> M{File to<br/>open?}
    L --> M
    M -->|Yes| N[Send :edit command]
    M -->|No| O([✅ Editor Ready])
    N --> O

    Error -.-> End([❌ Abort])
    O -.-> End

    style Start fill:#e1f5ff
    style O fill:#c8e6c9
    style Error fill:#ffcdd2
```

**Code Reference:** `src/editor/Editor.zig:40-120`

### 5.2 Redraw Event Loop

```mermaid
flowchart TD
    A[I/O Thread Running] --> B{Read msgpack<br/>notification}
    B -->|Error| C[Log Error]
    B -->|Success| D{Method name}

    D -->|redraw| E[Parse event array]
    D -->|Other| A

    E --> F{Event type}

    F -->|grid_line| G[Grid.updateLine<br/>Update cells]
    F -->|grid_cursor_goto| H[Update cursor pos]
    F -->|hl_attr_define| I[Store highlight attrs]
    F -->|mode_change| J[Update mode state]
    F -->|flush| K[Signal render needed]
    F -->|grid_resize| L[Grid.resize]
    F -->|grid_scroll| M[Grid.scroll region]

    G --> N{More events?}
    H --> N
    I --> N
    J --> N
    L --> N
    M --> N

    K --> O[Atomic flag: needs_render]
    O --> P[Renderer picks up<br/>on next vsync]

    N -->|Yes| F
    N -->|No| A

    C --> A

    style K fill:#fff3e0
    style O fill:#ffebee
    style P fill:#e8f5e9
```

**Code Reference:** `src/editor/Editor.zig:150-200`

---

## 6. Data Flow

### 6.1 Key Input Path

```mermaid
sequenceDiagram
    participant User
    participant NSView as EditorNSView<br/>(Swift)
    participant CAPI as C API
    participant Editor as Editor.zig
    participant Trans as InputTranslator.zig
    participant RPC as MsgpackRpc
    participant Nvim as nvim

    User->>NSView: keyDown(event)
    NSView->>NSView: convertKeyEvent()<br/>NSEvent → ghostty_input_key_s

    Note over NSView: Ctrl+W pressed

    NSView->>CAPI: ghostty_editor_surface_key(surface, key)
    CAPI->>Editor: handleKeyInput(key, mods)
    Editor->>Trans: translate(key, mods)

    Note over Trans: Returns "<C-w>"

    Trans-->>Editor: "<C-w>"
    Editor->>RPC: notify("nvim_input", "<C-w>")
    RPC->>Nvim: [msgpack notification]

    Note over Nvim: Processes command

    Nvim->>RPC: [redraw events...]
    RPC->>Editor: grid updates
    Editor->>NSView: Render updated UI
    NSView->>User: Visual feedback
```

### 6.2 Grid Cell Rendering

```mermaid
flowchart LR
    A[Neovim Grid Event<br/>grid_line] --> B[UIProtocol.parseGridLine]
    B --> C[Grid.updateLine]

    C --> D[Cell Array<br/>text + hl_id]
    D --> E[HighlightTable.get hl_id]
    E --> F[RGB Attributes<br/>fg/bg/bold/italic]

    F --> G[toRendererCells]
    G --> H[Renderer Cell Format<br/>Same as Terminal]

    H --> I[Metal Shader Pipeline]
    I --> J[GPU Framebuffer]
    J --> K[Display on Screen]

    style A fill:#fff3e0
    style D fill:#e1f5ff
    style H fill:#f3e5f5
    style I fill:#e8f5e9
```

**Key Insight:** Grid cells from Neovim are converted to the exact same format that Ghostty's terminal uses, allowing both to share the GPU rendering pipeline.

**Code Reference:** `src/editor/Grid.zig:200-250`

---

## 7. Edge Cases & Error Handling

### 7.1 Common Issues

```mermaid
flowchart TD
    A{Issue Type} --> B[Neovim Crash]
    A --> C[RPC Timeout]
    A --> D[Invalid Grid Size]
    A --> E[Lost Connection]

    B --> F{isAlive check}
    F -->|Dead| G[Show error:<br/>'Neovim crashed']
    F -->|Alive| H[Attempt reconnect]

    C --> I[Log warning]
    I --> J[Retry request<br/>max 3 times]

    D --> K[Clamp to min/max]
    K --> L[Resize grid]
    L --> M[Send nvim_ui_try_resize]

    E --> N[Detect EndOfStream]
    N --> O[Graceful shutdown]
    O --> P[Close surface]

    G -.-> End([User notified])
    H -.-> End
    J -.-> End
    M -.-> End
    P -.-> End

    style G fill:#ffcdd2
    style P fill:#ffcdd2
```

### 7.2 Handled Scenarios

| Scenario | Detection | Handling |
|----------|-----------|----------|
| **Neovim not installed** | `NeovimProcess.spawn()` fails | Show error dialog, disable editor |
| **RPC decode error** | `msgpack.decode()` returns error | Log + skip event, continue reading |
| **Unknown UI event** | Event name not recognized | Store as `.unknown`, ignore gracefully |
| **Grid overflow** | Cell position > grid size | Clamp to bounds, log warning |
| **Resize during animation** | Multiple resize calls | Debounce, use latest size |
| **Subprocess died** | `isAlive()` returns false | Close editor surface, show notification |

**Code References:**
- `src/editor/NeovimProcess.zig:50-70` - Process spawning
- `src/editor/MsgpackRpc.zig:100-150` - Error handling
- `src/editor/UIProtocol.zig:200-220` - Unknown event handling

---

## 8. Configuration & Constants

### 8.1 Default Settings

```zig
// src/editor/Editor.zig

pub const EditorConfig = struct {
    width: u32,              // Pixel width
    height: u32,             // Pixel height
    working_dir: ?[]const u8 = null,
    file_to_open: ?[]const u8 = null,
};

// Grid sizing (calculated from font metrics)
const cell_width = font_grid.cell_width;   // e.g., 9px
const cell_height = font_grid.cell_height; // e.g., 18px
const cols = width / cell_width;           // e.g., 800/9 = 88 cols
const rows = height / cell_height;         // e.g., 600/18 = 33 rows
```

### 8.2 Neovim Attach Options

```zig
// src/editor/Editor.zig:80-90

const options = .{
    .rgb = true,              // Use RGB colors (required)
    .ext_linegrid = true,     // Enable line-based grid updates
    .ext_multigrid = false,   // Disable for now (single grid)
    // Future: .ext_popupmenu, .ext_cmdline for external UI
};
```

### 8.3 Input Translation Map

Special keys mapped in `src/editor/InputTranslator.zig`:

| Key | Neovim Notation |
|-----|-----------------|
| Enter | `<CR>` |
| Escape | `<Esc>` |
| Backspace | `<BS>` |
| Tab | `<Tab>` |
| Arrow Up | `<Up>` |
| Ctrl+W | `<C-w>` |
| Cmd+S | `<D-s>` |
| Shift+Insert | `<S-Insert>` |

---

## 9. Build System Integration

### 9.1 Dependency Management

**File:** `build.zig.zon` (Lines 62-67)

```zig
.msgpack = .{
    // zigcc/zig-msgpack - MessagePack for Neovim RPC
    .url = "https://github.com/zigcc/zig-msgpack/archive/refs/heads/main.tar.gz",
    .hash = "zig_msgpack-0.0.14-evvueGolBQBs_m726tBf4ISJQqC926AM96EtxZy9LUaI",
    .lazy = true,
},
```

**File:** `src/build/SharedDeps.zig` (Lines 231-237)

```zig
// MessagePack - for Neovim RPC communication
if (b.lazyDependency("msgpack", .{
    .target = target,
    .optimize = optimize,
})) |msgpack_dep| {
    step.root_module.addImport("msgpack", msgpack_dep.module("msgpack"));
}
```

### 9.2 Build Process

```bash
# Build GhosttyKit.xcframework (includes editor module)
/opt/homebrew/opt/zig@0.14/bin/zig build

# Build macOS app with Xcode
xcodebuild -scheme Ghostty -configuration Debug -derivedDataPath build
```

**Platforms:**
- macOS arm64 (Apple Silicon)
- macOS x86_64 (Intel)
- iOS (future)

---

## 10. C API Surface

### 10.1 Exported Functions

**File:** `src/main_c.zig` (Lines 118-211)

```c
// Create editor surface
ghostty_editor_surface_t ghostty_editor_surface_new(
    ghostty_app_t app,
    const ghostty_editor_config_s* config
);

// Cleanup
void ghostty_editor_surface_free(ghostty_editor_surface_t surface);

// File operations
void ghostty_editor_open_file(ghostty_editor_surface_t surface, const char* path);
void ghostty_editor_open_directory(ghostty_editor_surface_t surface, const char* path);
void ghostty_editor_command(ghostty_editor_surface_t surface, const char* command);

// Rendering
void ghostty_editor_surface_draw(ghostty_editor_surface_t surface);
void ghostty_editor_surface_set_size(ghostty_editor_surface_t surface, uint32_t width, uint32_t height);

// Input
bool ghostty_editor_surface_key(ghostty_editor_surface_t surface, ghostty_input_key_s key);
void ghostty_editor_surface_mouse_button(
    ghostty_editor_surface_t surface,
    int mouse_state,    // C enum (GHOSTTY_MOUSE_PRESS, etc.)
    int button,         // C enum (GHOSTTY_MOUSE_LEFT, etc.)
    int mods            // C enum (GHOSTTY_MODS_CTRL, etc.)
);
```

**Current Status:** Stub implementations (log warnings, return null)

**Next Step:** Connect to `Editor.zig` implementation

---

## 11. Swift UI Integration

### 11.1 View Hierarchy

```mermaid
graph TD
    A[EditorView.swift<br/>SwiftUI View] --> B[EditorSurfaceView.swift<br/>NSViewRepresentable]
    B --> C[EditorNSView<br/>NSView subclass]

    C --> D[Metal Layer<br/>CAMetalLayer]
    D --> E[C API Bridge]
    E --> F[libghostty<br/>Editor.zig]

    A --> G[EditorController<br/>@ObservableObject]
    G --> E

    style A fill:#e3f2fd
    style C fill:#fff3e0
    style F fill:#ffebee
```

### 11.2 Key Swift Files

**EditorView.swift** (Lines 1-22)
```swift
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
```

**EditorSurfaceView.swift** (Lines 33-52)
```swift
override func keyDown(with event: NSEvent) {
    guard let surface = surface else { return }

    // Convert NSEvent to ghostty_input_key_s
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
```

---

## 12. Testing Strategy

### 12.1 Manual Testing Checklist

- [ ] **Neovim Spawning**
  - [ ] Editor surface creates without crashing
  - [ ] `nvim --embed` process appears in Activity Monitor
  - [ ] Process dies when surface is closed

- [ ] **Basic Input**
  - [ ] Typing characters appears in editor
  - [ ] Backspace/Delete works
  - [ ] Arrow keys move cursor

- [ ] **Modes**
  - [ ] ESC switches to normal mode
  - [ ] `i` switches to insert mode
  - [ ] Mode indicator updates

- [ ] **File Operations**
  - [ ] `:e file.txt` opens file
  - [ ] `:w` saves file
  - [ ] `:q` closes editor

- [ ] **Resize**
  - [ ] Window resize updates grid size
  - [ ] No visual glitches during resize
  - [ ] Text reflows correctly

- [ ] **Error Handling**
  - [ ] Invalid command shows error
  - [ ] Killing nvim process shows warning
  - [ ] Graceful degradation

### 12.2 Integration Tests (TODO)

```zig
// Future: src/editor/tests.zig

test "NeovimProcess spawns and responds" {
    const proc = try NeovimProcess.spawn(allocator, null);
    defer proc.deinit();

    try testing.expect(proc.isAlive());
}

test "MsgpackRpc call and response" {
    // Test nvim_eval("2+2") returns 4
}

test "Grid updates from grid_line event" {
    // Parse mock event and verify grid state
}
```

---

## 13. Implementation Roadmap

### ✅ Phase 1: Core Infrastructure (COMPLETE)

- [x] Create `src/editor/` module structure
- [x] Implement `NeovimProcess.zig` (spawn, lifecycle)
- [x] Implement `MsgpackRpc.zig` (encode/decode, call/notify)
- [x] Implement `UIProtocol.zig` (event parsing)
- [x] Implement `Grid.zig` (cell storage, updates)
- [x] Implement `InputTranslator.zig` (key mapping)
- [x] Add C API exports in `main_c.zig`
- [x] Create Swift UI files (EditorView, EditorController, EditorSurfaceView)
- [x] Integrate msgpack dependency into build system
- [x] Verify compilation on macOS (arm64 + x86_64)

### 🚧 Phase 2: Neovim Integration (IN PROGRESS)

- [ ] Connect C API to `Editor.zig` implementation
- [ ] Test Neovim process spawning end-to-end
- [ ] Verify RPC communication (attach, input, redraw)
- [ ] Implement basic rendering (grid → Metal cells)
- [ ] Test keyboard input → Neovim → update cycle

### 🔜 Phase 3: Split-View UI

- [ ] Design split-view layout in Swift (NSSplitViewController)
- [ ] Embed Ghostty terminal pane (left sidebar)
- [ ] Embed Editor pane (main area)
- [ ] Add resizable dividers
- [ ] Implement tab management

### 🔜 Phase 4: Polish & Features

- [ ] File explorer sidebar (native Swift)
- [ ] Status bar (mode, file, cursor position)
- [ ] Command palette
- [ ] Settings/preferences UI
- [ ] Theme system
- [ ] LSP integration (via Neovim)

---

## 14. Known Limitations & Future Work

### Current Limitations

1. **Stub C API**: Functions log warnings but don't create editor yet
2. **No Rendering**: Grid updates work but not connected to Metal renderer
3. **Single Grid**: `ext_multigrid` disabled (no floating windows yet)
4. **No External UI**: Popupmenu, cmdline rendered inside Neovim grid
5. **No Clipboard Sync**: Copy/paste not integrated with macOS

### Future Enhancements

1. **Multi-Grid Support**: Enable floating windows, popupmenu, cmdline
2. **LSP Status**: Show diagnostics in status bar
3. **Session Persistence**: Save/restore Neovim sessions with tabs
4. **Custom Themes**: Expose Neovim colorscheme to macOS theme system
5. **Git Integration**: Native Swift UI for git operations
6. **Project Management**: Workspace awareness, build tasks
7. **Debugging**: DAP protocol integration
8. **Extensions**: Plugin system for custom tools

---

## 15. Troubleshooting

### Build Issues

**Problem:** `error: cannot find 'msgpack' in scope`

**Solution:** Ensure `build.zig.zon` has correct hash:
```bash
# Clear cache and rebuild
rm -rf ~/.cache/zig
/opt/homebrew/opt/zig@0.14/bin/zig build
```

**Problem:** `zig version mismatch`

**Solution:** Use Zig 0.14.0 exactly:
```bash
brew install zig@0.14
export PATH="/opt/homebrew/opt/zig@0.14/bin:$PATH"
```

### Runtime Issues

**Problem:** App crashes on launch

**Solution:** Check Console.app for crash logs:
```bash
log stream --predicate 'subsystem == "com.mitchellh.ghostty.debug"' --level info
```

**Problem:** Neovim not found

**Solution:** Install Neovim and ensure it's in PATH:
```bash
brew install neovim
which nvim  # Should output /opt/homebrew/bin/nvim
```

---

## 16. Resources

### Documentation

- [Ghostty Docs](https://ghostty.org/docs) - Original terminal emulator
- [Neovim UI Protocol](https://neovim.io/doc/user/ui.html) - Official UI spec
- [MessagePack-RPC](https://github.com/msgpack-rpc/msgpack-rpc) - RPC specification
- [Zig Language](https://ziglang.org/documentation/master/) - Zig reference

### Related Projects

- [Neovide](https://github.com/neovide/neovide) - Rust GUI for Neovim
- [VimR](https://github.com/qvacua/vimr) - macOS Neovim GUI
- [Nova](https://nova.app/) - Native macOS editor (inspiration)

### Repository

- **Fork:** `ghostvim` (based on `ghostty-org/ghostty`)
- **Branch:** `feature/neovim-embed`
- **Primary Authors:** @mikeyanderson

---

## Appendix: File Reference Quick Links

### Zig Core (`src/editor/`)

- `Editor.zig` - Main orchestration (400+ lines)
- `NeovimProcess.zig` - Process lifecycle (80 lines)
- `MsgpackRpc.zig` - RPC client (250 lines)
- `UIProtocol.zig` - Event parsing (300+ lines)
- `Grid.zig` - Cell grid state (200 lines)
- `InputTranslator.zig` - Key mapping (150 lines)

### Swift UI (`macos/Sources/`)

- `EditorSurfaceView.swift` - NSView wrapper (80 lines)
- `Features/Editor/EditorView.swift` - SwiftUI view (22 lines)
- `Features/Editor/EditorController.swift` - Lifecycle (60 lines)

### Build System

- `build.zig.zon` - Dependencies (lines 62-67)
- `src/build/SharedDeps.zig` - Integration (lines 231-237)
- `src/main_c.zig` - C API exports (lines 103-211)

### Configuration

- `include/ghostty.h` - C headers (lines 914-979)
- `GHOSTVIM_README.md` - Detailed implementation guide

---

**Last Updated:** December 18, 2024
**Status:** Phase 1 Complete, Phase 2 In Progress
**Contributors:** @mikeyanderson + Claude Code
