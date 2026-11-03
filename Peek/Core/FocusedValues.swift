import SwiftUI

extension FocusedValues {
    /// 当前聚焦窗口的 Workspace，菜单命令通过它操作。UI 用 `.focusedSceneValue(\.workspace, ...)` 提供。
    @Entry var workspace: Workspace?
}

/// 侧栏可见状态，全局记住。`@AppStorage(sidebarVisibleKey)`，默认 true。
let sidebarVisibleKey = "peek.sidebarVisible"
