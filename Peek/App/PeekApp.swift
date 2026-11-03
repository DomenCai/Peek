import SwiftUI

@main
struct PeekApp: App {
    var body: some Scene {
        WindowGroup(for: URL.self) { $target in
            if let target {
                WorkspaceHost(target: target)
            }
        }
    }
}

/// 为一个窗口创建并持有 Workspace，再交给 UI 层的 `WorkspaceWindow`。
struct WorkspaceHost: View {
    @State private var workspace: Workspace

    init(target: URL) {
        _workspace = State(initialValue: Workspace(target: target))
    }

    var body: some View {
        WorkspaceWindow(workspace: workspace)
    }
}
