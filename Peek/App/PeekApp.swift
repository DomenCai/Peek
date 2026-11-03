import AppKit
import SwiftUI
import WebKit

struct WorkspaceTarget: Hashable, Codable {
    let id: UUID
    let url: URL
}

@main
struct PeekApp: App {
    @NSApplicationDelegateAdaptor(PeekDelegate.self) private var delegate

    init() {
        // 必须早于 AppKit 处理启动事件，否则上次异常退出会先出现恢复窗口提示。
        UserDefaults.standard.set(true, forKey: "ApplePersistenceIgnoreState")
        UserDefaults.standard.set(false, forKey: "NSQuitAlwaysKeepsWindows")
    }

    var body: some Scene {
        WindowGroup(id: "workspace", for: WorkspaceTarget.self) { $target in
            if let target {
                WorkspaceHost(target: target.url)
            } else {
                LaunchHost()
            }
        }
        .defaultSize(width: 1000, height: 760)
        .windowToolbarStyle(.unified)
        .commands { WorkspaceCommands() }
        .restorationBehavior(.disabled)

        Settings { SettingsView() }
    }
}

/// 为一个窗口创建并持有 Workspace，再交给 UI 层的 `WorkspaceWindow`。
struct WorkspaceHost: View {
    @Environment(\.openWindow) private var openWindow
    @State private var workspace: Workspace

    init(target: URL) {
        _workspace = State(initialValue: Workspace(target: target))
    }

    var body: some View {
        WorkspaceWindow(workspace: workspace)
            .webViewContentBackground(.hidden)
            .background(WindowRegistration { window in
                PeekDelegate.shared.configure(openWindow)
                PeekDelegate.shared.register(workspace, window: window)
            })
    }
}

private struct LaunchHost: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Color.clear.frame(width: 1, height: 1)
            .background(WindowRegistration { window in
                window.orderOut(nil)
                PeekDelegate.shared.configure(openWindow)
                // WindowGroup 初始的空值只负责提供 openWindow 环境，不留空白阅读窗口。
                DispatchQueue.main.async { window.close() }
            })
    }
}

private struct WorkspaceCommands: Commands {
    @FocusedValue(\.workspace) private var workspace
    @AppStorage(sidebarVisibleKey) private var sidebarVisible = true

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("打开…") { PeekDelegate.shared.chooseTarget() }
                .keyboardShortcut("o", modifiers: .command)
        }
        CommandGroup(replacing: .sidebar) {
            Button(sidebarVisible ? "隐藏侧栏" : "显示侧栏") { sidebarVisible.toggle() }
                .keyboardShortcut("b", modifiers: .command)
        }
        CommandGroup(after: .toolbar) {
            Button(workspace?.mode == .source ? "显示预览" : "显示源码") {
                guard let workspace else { return }
                workspace.mode = workspace.mode == .preview ? .source : .preview
            }
            .keyboardShortcut("e", modifiers: .command)
            .disabled(workspace?.currentFile == nil)
            Button("导出 PDF…") {
                guard let workspace else { return }
                Task { await workspace.exportPDF() }
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])
            .disabled(workspace?.currentFile == nil || workspace?.isExporting == true)
        }
    }
}

/// 仅在 NSView 真正挂到窗口后登记，避免用窗口标题猜测文档所属窗口。
private struct WindowRegistration: NSViewRepresentable {
    let attached: (NSWindow) -> Void

    func makeNSView(context: Context) -> WindowProbe {
        let view = WindowProbe()
        view.attached = attached
        return view
    }
    func updateNSView(_ nsView: WindowProbe, context: Context) {}

    final class WindowProbe: NSView {
        var attached: ((NSWindow) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window {
                DispatchQueue.main.async { [weak self, weak window] in
                    if let window { self?.attached?(window) }
                }
            }
        }
    }
}
