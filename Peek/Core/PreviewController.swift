import AppKit
import Foundation
import Observation
import WebKit

/// 持有预览用的 `WebPage`。重新渲染时保持滚动位置。
@MainActor @Observable
final class PreviewController {
    let page: WebPage
    var onOpenFile: ((URL) -> Void)?
    /// 文件拖到预览区时 WebKit 会发起 file:// 跳转，拦下后交给这里。
    var onDrop: ((URL) -> Void)?
    var onError: ((String) -> Void)?
    private(set) var isReady = false
    @ObservationIgnored let resources = LocalResources()
    @ObservationIgnored private let navigation = PreviewNavigation()
    @ObservationIgnored private var rendering: Task<Void, Never>?
    @ObservationIgnored private var file: URL?

    init() {
        var configuration = WebPage.Configuration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.suppressesIncrementalRendering = true
        configuration.urlSchemeHandlers = [URLScheme("peek-resource")!: resources, URLScheme("peek-file")!: resources]
        page = WebPage(configuration: configuration, navigationDecider: navigation)
        navigation.open = { [weak self] in self?.onOpenFile?($0) }
        navigation.drop = { [weak self] in self?.onDrop?($0) }
    }

    func show(text: String, fileURL: URL) {
        rendering?.cancel()
        let preserve = file == fileURL && isReady
        file = fileURL
        navigation.currentFile = fileURL
        isReady = false
        rendering = Task { [weak self] in
            guard let self else { return }
            do {
                let html = try await MarkdownRenderer.shared.document(text: text, fileURL: fileURL)
                try Task.checkCancellation()
                let position: Double
                if preserve {
                    position = try await page.callJavaScript("return window.scrollY") as? Double ?? 0
                } else { position = 0 }
                try Task.checkCancellation()
                for try await _ in page.load(html: html, baseURL: LocalResources.documentURL(fileURL)) {
                    try Task.checkCancellation()
                }
                try await page.callJavaScript(Self.waitForRendering)
                try Task.checkCancellation()
                try await page.callJavaScript("window.scrollTo(0, position)", arguments: ["position": position])
                isReady = true
            } catch {
                if !Task.isCancelled { onError?("预览失败：\(error.localizedDescription)") }
            }
        }
    }

    func stop() {
        rendering?.cancel()
        page.stopLoading()
    }

    static let waitForRendering = """
    if (!window.peekReady) throw new Error('Preview scripts did not load');
    return await Promise.race([window.peekReady,
      new Promise((_, reject) => setTimeout(() => reject(new Error('Rendering timed out')), 20000))]);
    """
}

@MainActor
private final class PreviewNavigation: WebPage.NavigationDeciding {
    var open: ((URL) -> Void)?
    var drop: ((URL) -> Void)?
    var currentFile: URL?

    func decidePolicy(for action: WebPage.NavigationAction,
                      preferences: inout WebPage.NavigationPreferences) async -> WKNavigationActionPolicy {
        guard let url = action.request.url else { return .cancel }
        if action.navigationType == .linkActivated {
            if ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
                NSWorkspace.shared.open(url)
                return .cancel
            }
            if let file = LocalResources.fileURL(url) {
                if file == currentFile, url.fragment != nil { return .allow }
                open?(file)
                return .cancel
            }
            return .cancel
        }
        // 文档只经 peek-file 加载，file:// 跳转只可能来自拖入。
        if url.isFileURL {
            drop?(url)
            return .cancel
        }
        // 只允许 native 发起的本地文档加载，不允许文档跳转远程页面。
        return ["about", "peek-file"].contains(url.scheme ?? "") ? .allow : .cancel
    }
}
