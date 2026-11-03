import SwiftUI

/// 窗口根视图（UI 层实现）。
struct WorkspaceWindow: View {
    let workspace: Workspace

    var body: some View {
        Text(workspace.root.path)
    }
}
