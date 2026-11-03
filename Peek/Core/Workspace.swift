import Foundation
import Observation
import PDFKit

/// 一个窗口的全部状态：一个根目录 + 当前一个文件。
///
/// 契约（UI 只依赖这里的公开成员）：
/// - `tree` 是侧栏数据，外部修改后自动刷新。
/// - `text` 是当前文件内容，源码模式直接双向绑定；切回预览、切换文件、`close()` 时写盘。
/// - `preview.page` 交给 SwiftUI `WebView` 显示；md 渲染为预览，其它文本文件以等宽纯文本显示。
/// - `exportPDF()` 完成后 `pdfPreview` 非 nil，UI 据此弹分页预览；确认后 UI 调 `savePDF(to:)`，取消则置 nil。
@MainActor @Observable
final class Workspace {
    enum Mode: Sendable { case preview, source }

    private(set) var root: URL
    private(set) var tree: [FileNode] = []
    private(set) var currentFile: URL?
    var text: String = ""
    /// 从 `.source` 切到 `.preview` 时保存并重新渲染。
    var mode: Mode = .preview
    var pdfPreview: PDFDocument?
    /// 最近一次失败（读写、导出）的用户可读描述；UI 展示后置 nil。
    var errorMessage: String?

    let preview = PreviewController()

    /// `target` 为文件时根取其所在目录；为目录时以它为根，有 README 先显示 README。
    init(target: URL) {
        root = target.hasDirectoryPath ? target : target.deletingLastPathComponent()
        currentFile = target.hasDirectoryPath ? nil : target
    }

    var isMarkdown: Bool { false }
    var canGoUp: Bool { root.path != "/" }

    /// 同根内切换文件（先保存当前文件）。
    func open(_ file: URL) {}
    /// 根目录换成上一级。
    func goUp() {}
    func save() {}
    /// 窗口关闭时调用：保存并停止监听。
    func close() {}
    func exportPDF() async {}
    func savePDF(to url: URL) throws {}
}
