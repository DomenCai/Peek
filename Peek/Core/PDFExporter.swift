import AppKit
import PDFKit
import WebKit

@MainActor
final class PDFExporter: NSObject, WKNavigationDelegate {
    private var loaded: CheckedContinuation<Void, Error>?
    private var printed: CheckedContinuation<Bool, Never>?

    func export(text: String, file: URL, root: URL) async throws -> PDFDocument {
        let html = try await MarkdownRenderer.shared.document(text: text, fileURL: file, printing: true)
        let resources = LocalResources()
        resources.root = root
        let handler = PrintResourceHandler(resources: resources)
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.setURLSchemeHandler(handler, forURLScheme: "peek-file")
        configuration.setURLSchemeHandler(handler, forURLScheme: "peek-resource")
        let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 627, height: 900), configuration: configuration)
        webView.navigationDelegate = self
        // 离屏但有窗口，让 WebKit 正常完成字体和 SVG 布局。
        let window = NSWindow(contentRect: NSRect(x: -10_000, y: -10_000, width: 627, height: 900),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = webView
        window.orderFront(nil)
        defer { webView.stopLoading(); window.close() }
        let timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(30)) }
            catch { return }
            self?.finishLoading(.failure(URLError(.timedOut)))
        }
        defer { timeout.cancel() }
        try await withCheckedThrowingContinuation { continuation in
            loaded = continuation
            webView.loadHTMLString(html, baseURL: LocalResources.documentURL(file))
        }
        _ = try await webView.callAsyncJavaScript(PreviewController.waitForRendering, contentWorld: .page)
        try Task.checkCancellation()
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent("Peek-\(UUID().uuidString).pdf")
        defer {
            do { try FileManager.default.removeItem(at: destination) }
            catch { NSLog("PDF temporary file cleanup failed: %@", error.localizedDescription) }
        }
        let info = NSPrintInfo()
        info.paperSize = NSSize(width: 595.276, height: 841.89)
        info.topMargin = 20 * 72 / 25.4
        info.bottomMargin = 22 * 72 / 25.4
        info.leftMargin = 22 * 72 / 25.4
        info.rightMargin = 22 * 72 / 25.4
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.jobDisposition = .save
        info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = destination
        let operation = webView.printOperation(with: info)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        // WKPrintingView 需要在后台等待分页 IPC；主线程同步 run() 会拿到未确定的页数。
        operation.canSpawnSeparateThread = true
        let succeeded = await withCheckedContinuation { continuation in
            printed = continuation
            operation.runModal(for: window, delegate: self, didRun: #selector(printFinished(_:success:context:)), contextInfo: nil)
        }
        guard succeeded, let document = PDFDocument(url: destination), document.pageCount > 0 else {
            throw CocoaError(.fileWriteUnknown)
        }
        return try numberPages(document)
    }

    @objc nonisolated private func printFinished(_ operation: NSPrintOperation, success: Bool, context: UnsafeMutableRawPointer?) {
        // AppKit 在打印线程回调，不能直接访问 MainActor 上的 continuation。
        Task { @MainActor in
            let continuation = printed
            printed = nil
            continuation?.resume(returning: success)
        }
    }

    private func numberPages(_ source: PDFDocument) throws -> PDFDocument {
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data), let context = CGContext(consumer: consumer, mediaBox: nil, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        for index in 0..<source.pageCount {
            guard let page = source.page(at: index) else { throw CocoaError(.fileReadCorruptFile) }
            var bounds = page.bounds(for: .mediaBox)
            let box = NSData(bytes: &bounds, length: MemoryLayout<CGRect>.size)
            context.beginPDFPage([kCGPDFContextMediaBox: box] as CFDictionary)
            context.setFillColor(NSColor(red: 245/255, green: 244/255, blue: 237/255, alpha: 1).cgColor)
            context.fill(bounds)
            page.draw(with: .mediaBox, to: context)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            let label = NSAttributedString(string: "\(index + 1) / \(source.pageCount)", attributes: [
                .font: NSFont.systemFont(ofSize: 9),
                .foregroundColor: NSColor(red: 107/255, green: 106/255, blue: 100/255, alpha: 1)
            ])
            label.draw(at: NSPoint(x: bounds.midX - label.size().width / 2, y: 28))
            NSGraphicsContext.restoreGraphicsState()
            context.endPDFPage()
        }
        context.closePDF()
        guard let result = PDFDocument(data: data as Data) else { throw CocoaError(.fileReadCorruptFile) }
        // 重绘只带走页面内容，链接注释要搬过来；页内跳转的目标页换成新文档里对应的页。
        for index in 0..<source.pageCount {
            guard let from = source.page(at: index), let to = result.page(at: index) else { throw CocoaError(.fileReadCorruptFile) }
            for annotation in from.annotations {
                if let destination = annotation.destination, let page = destination.page,
                   let target = result.page(at: source.index(for: page)) {
                    annotation.destination = PDFDestination(page: target, at: destination.point)
                }
                from.removeAnnotation(annotation)
                to.addAnnotation(annotation)
            }
        }
        return result
    }

    private func finishLoading(_ result: Result<Void, Error>) {
        let continuation = loaded
        loaded = nil
        continuation?.resume(with: result)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finishLoading(.success(())) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finishLoading(.failure(error)) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        finishLoading(.failure(error))
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { finishLoading(.failure(URLError(.networkConnectionLost))) }
}
