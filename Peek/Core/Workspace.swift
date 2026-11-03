import Foundation
import Observation
import PDFKit

/// 一个窗口的全部状态：一个根目录 + 当前一个文件。`root` 为 nil 时是还没选目录的空窗口。
///
/// 契约（UI 只依赖这里的公开成员）：
/// - `tree` 是侧栏数据，外部修改后自动刷新。
/// - `text` 是当前文件内容，源码模式直接双向绑定；切回预览、切换文件、`close()` 时写盘。
/// - `preview.page` 交给 SwiftUI `WebView` 显示；md 渲染为预览，其它文本文件以等宽纯文本显示。
/// - `exportPDF()` 完成后 `pdfPreview` 非 nil，UI 据此弹分页预览；确认后 UI 调 `savePDF(to:)`，取消则置 nil。
@MainActor @Observable
final class Workspace {
    enum Mode: Sendable { case preview, source }

    private(set) var root: URL?
    private(set) var tree: [FileNode] = []
    private(set) var currentFile: URL?
    var text: String = ""
    /// 从 `.source` 切到 `.preview` 时保存并重新渲染。
    var mode: Mode = .preview {
        didSet {
            if oldValue == .source, mode == .preview {
                save()
                render()
            }
        }
    }
    var pdfPreview: PDFDocument?
    /// 最近一次失败（读写、导出）的用户可读描述；UI 展示后置 nil。
    var errorMessage: String?

    let preview = PreviewController()
    var openOutsideRoot: ((URL) -> Void)?
    private(set) var isExporting = false
    @ObservationIgnored private var savedText = ""
    @ObservationIgnored private var encoding = String.Encoding.utf8
    @ObservationIgnored private var watcher: DirectoryWatcher?
    @ObservationIgnored private var scan: Task<TextFiles.Scan, Never>?
    @ObservationIgnored private var refresh: Task<Void, Never>?
    @ObservationIgnored private var closed = false

    init(target: URL? = nil) {
        preview.onError = { [weak self] in self?.errorMessage = $0 }
        preview.onOpenFile = { [weak self] in self?.open($0) }
        preview.onDrop = { [weak self] in self?.drop($0) }
        if let target { load(target) }
    }

    var isMarkdown: Bool { ["md", "markdown"].contains(currentFile?.pathExtension.lowercased() ?? "") }

    /// 让本窗口显示 `target`：为目录时以它为根，有 README 先显示 README；为文件时根取其所在目录。
    /// 换根时当前文件若不在新根内就关掉（先保存）。
    func load(_ target: URL) {
        guard !closed else { return }
        let target = target.standardizedFileURL.resolvingSymlinksInPath()
        let isDirectory = Self.isDirectory(target)
        let directory = isDirectory ? target : target.deletingLastPathComponent()
        if directory != root {
            guard saveCurrent() else { return }
            root = directory
            preview.resources.root = directory
            if let currentFile, !TextFiles.contains(currentFile, in: directory) { closeFile() }
            startWatching(directory)
            scanTree(directory, selectReadme: true)
        }
        if !isDirectory { open(target) }
    }

    /// 拖入本窗口：目录换根；文件按 `open` 规则，根外的交给其他窗口。空窗口直接载入。
    func drop(_ target: URL) {
        if root == nil || Self.isDirectory(target) { load(target) } else { open(target) }
    }

    /// 同根内切换文件（先保存当前文件）。
    func open(_ file: URL) {
        guard !closed else { return }
        let file = file.standardizedFileURL.resolvingSymlinksInPath()
        guard let root, TextFiles.contains(file, in: root) else { openOutsideRoot?(file); return }
        guard file != currentFile else { return }
        guard saveCurrent() else { return }
        do {
            let content = try TextFiles.read(file)
            currentFile = file
            text = content.text
            savedText = text
            encoding = content.encoding
            pdfPreview = nil
            render()
        } catch { errorMessage = "无法打开 \(file.lastPathComponent)：\(error.localizedDescription)" }
    }

    func save() { _ = saveCurrent() }

    /// 窗口关闭时调用：保存并停止监听。
    func close() {
        guard !closed else { return }
        guard saveForClosing() else { return }
        closed = true
        watcher?.stop()
        watcher = nil
        scan?.cancel()
        refresh?.cancel()
        preview.stop()
    }

    func saveForClosing() -> Bool {
        if !saveCurrent(), text != savedText {
            // 原目录不可写时仍保留可找回的编辑，不让关闭窗口静默丢数据。
            do {
                let recovery = try recoverEdits(in: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                    .appendingPathComponent("Peek/Recovery", isDirectory: true))
                errorMessage = "原文件保存失败；编辑已保存在 \(recovery.path)"
                savedText = text
            } catch {
                errorMessage = "保存和恢复副本均失败：\(error.localizedDescription)"
                return false
            }
        }
        return true
    }

    func exportPDF() async {
        guard let currentFile, let root, !isExporting else { return }
        isExporting = true
        defer { isExporting = false }
        do {
            let document = try await PDFExporter().export(text: text, file: currentFile, root: root)
            // 导出期间切换了文件就丢弃结果，否则旧内容会配上新文件名。
            if self.currentFile == currentFile { pdfPreview = document }
        } catch { errorMessage = "PDF 导出失败：\(error.localizedDescription)" }
    }

    func savePDF(to url: URL) throws {
        do {
            guard let data = pdfPreview?.dataRepresentation() else { throw CocoaError(.fileWriteUnknown) }
            try data.write(to: url, options: .atomic)
        } catch {
            errorMessage = "PDF 保存失败：\(error.localizedDescription)"
            throw error
        }
    }

    private func saveCurrent() -> Bool {
        guard let currentFile, text != savedText else { return true }
        do {
            let disk = try TextFiles.read(currentFile)
            if disk.text == text { savedText = text; encoding = disk.encoding; return true }
            if disk.text != savedText {
                try acceptExternal(disk)
                return true
            }
            guard let data = text.data(using: encoding) else { throw CocoaError(.fileWriteInapplicableStringEncoding) }
            try data.write(to: currentFile, options: .atomic)
            savedText = text
            return true
        } catch {
            errorMessage = "无法保存 \(currentFile.lastPathComponent)：\(error.localizedDescription)"
            return false
        }
    }

    private func acceptExternal(_ disk: (text: String, encoding: String.Encoding)) throws {
        if text != savedText, text != disk.text {
            let recovery = try recoverEdits(in: currentFile!.deletingLastPathComponent())
            errorMessage = "文件被外部修改，已载入外部版本；你的编辑保存在 \(recovery.path)"
        }
        text = disk.text
        savedText = disk.text
        encoding = disk.encoding
        render()
    }

    private func recoverEdits(in directory: URL) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = currentFile?.deletingPathExtension().lastPathComponent ?? "Untitled"
        let ext = currentFile?.pathExtension ?? "txt"
        let url = directory.appendingPathComponent("\(name).peek-recovered-\(UUID().uuidString).\(ext)")
        try Data(text.utf8).write(to: url, options: .withoutOverwriting)
        return url
    }

    private func closeFile() {
        currentFile = nil
        mode = .preview
        text = ""
        savedText = ""
        pdfPreview = nil
    }

    private static func isDirectory(_ url: URL) -> Bool {
        var isDirectory: ObjCBool = false
        FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
        return isDirectory.boolValue
    }

    func render() {
        if let currentFile { preview.show(text: text, fileURL: currentFile) }
    }

    private func startWatching(_ directory: URL) {
        watcher?.stop()
        do {
            watcher = try DirectoryWatcher(root: directory) { [weak self] in self?.filesChanged() }
        } catch { errorMessage = "无法监听目录：\(error.localizedDescription)" }
    }

    private func filesChanged() {
        refresh?.cancel()
        refresh = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(180)) }
            catch { return }
            guard let self, !closed, let root else { return }
            scanTree(root)
            guard let currentFile else { return }
            do {
                let disk = try TextFiles.read(currentFile)
                if disk.text != savedText { try acceptExternal(disk) }
            } catch { errorMessage = "无法刷新 \(currentFile.lastPathComponent)：\(error.localizedDescription)" }
        }
    }

    private func scanTree(_ directory: URL, selectReadme: Bool = false) {
        scan?.cancel()
        let job = Task.detached(priority: .utility) { TextFiles.scan(directory) }
        scan = job
        Task { [weak self] in
            let result = await job.value
            guard let self, !closed, !job.isCancelled, root == directory else { return }
            tree = result.nodes
            if let notice = result.notice { errorMessage = notice }
            if selectReadme, currentFile == nil {
                let readmes = tree.filter { !$0.isDirectory && $0.url.deletingPathExtension().lastPathComponent.lowercased() == "readme" }
                if let readme = readmes.first(where: { ["md", "markdown"].contains($0.url.pathExtension.lowercased()) }) ?? readmes.first {
                    open(readme.url)
                }
            }
        }
    }
}
