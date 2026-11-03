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
        // 无值的窗口（启动、Cmd+N、点 Dock 重开）是空窗口，选目录或拖入后才有内容。
        WindowGroup(id: "workspace", for: WorkspaceTarget.self) { $target in
            WorkspaceHost(target: target?.url)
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

    init(target: URL?) {
        _workspace = State(initialValue: Workspace(target: target))
    }

    var body: some View {
        WorkspaceWindow(workspace: workspace)
            .webViewContentBackground(.hidden)
            // 已有窗口时，Finder 打开事件交给现有窗口而不是让 SwiftUI 多建一个空窗口；真正的路由在 PeekDelegate。
            .handlesExternalEvents(preferring: [], allowing: ["*"])
            .background(WindowRegistration { window in
                PeekDelegate.shared.register(workspace, window: window, openWindow: openWindow)
            })
    }
}

private struct WorkspaceCommands: Commands {
    @FocusedValue(\.workspace) private var workspace
    @FocusedBinding(\.sidebarVisible) private var sidebarVisible

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("新建窗口") { PeekDelegate.shared.newWindow() }
                .keyboardShortcut("n", modifiers: .command)
            Button("打开…") { PeekDelegate.shared.chooseTarget() }
                .keyboardShortcut("o", modifiers: .command)
        }
        CommandGroup(replacing: .sidebar) {
            Button(sidebarVisible == false ? "显示侧栏" : "隐藏侧栏") { sidebarVisible?.toggle() }
                .keyboardShortcut("b", modifiers: .command)
                .disabled(sidebarVisible == nil)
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
