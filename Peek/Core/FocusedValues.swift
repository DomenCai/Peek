import SwiftUI

extension FocusedValues {
    /// 当前聚焦窗口的 Workspace，菜单命令通过它操作。UI 用 `.focusedSceneValue(\.workspace, ...)` 提供。
    @Entry var workspace: Workspace?
    /// 当前聚焦窗口的侧栏可见状态，Cmd+B 通过它切换。
    @Entry var sidebarVisible: Binding<Bool>?
}

/// 各窗口独立显隐侧栏；这里只记住最后一次的选择，作为新窗口的初始状态，默认 true。
let sidebarVisibleKey = "peek.sidebarVisible"
