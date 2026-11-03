import Foundation
import UniformTypeIdentifiers
import WebKit

/// 只授权当前根目录和随 App 打包的资源；解析符号链接后再次检查边界。
final class LocalResources: @unchecked Sendable, URLSchemeHandler {
    private let lock = NSLock()
    private var directory = URL(fileURLWithPath: "/nonexistent")
    private let bundled = Bundle.main.resourceURL!.appendingPathComponent("Resources", isDirectory: true)

    var root: URL {
        get { lock.withLock { directory } }
        set { lock.withLock { directory = newValue.resolvingSymlinksInPath() } }
    }

    static func documentURL(_ file: URL) -> URL {
        var parts = URLComponents()
        parts.scheme = "peek-file"
        parts.host = "local"
        parts.path = file.path
        return parts.url!
    }

    static func fileURL(_ url: URL) -> URL? {
        guard url.scheme == "peek-file", url.host == "local" else { return nil }
        return URL(fileURLWithPath: url.path).standardizedFileURL
    }

    func resource(_ request: URLRequest) throws -> (URLResponse, Data) {
        guard let url = request.url else { throw URLError(.badURL) }
        let file: URL
        let boundary: URL
        if url.scheme == "peek-resource", url.host == "bundle" {
            boundary = bundled
            file = bundled.appendingPathComponent(url.path)
        } else if let local = Self.fileURL(url) {
            boundary = root
            file = local
        } else { throw URLError(.unsupportedURL) }
        guard TextFiles.contains(file, in: boundary) else { throw CocoaError(.fileReadNoPermission) }
        let data = try Data(contentsOf: file)
        let mime: String
        switch file.pathExtension.lowercased() {
        case "js": mime = "application/javascript"
        case "css": mime = "text/css"
        case "woff2": mime = "font/woff2"
        default: mime = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        }
        return (URLResponse(url: url, mimeType: mime, expectedContentLength: data.count, textEncodingName: nil), data)
    }

    func reply(for request: URLRequest) -> AsyncThrowingStream<URLSchemeTaskResult, Error> {
        AsyncThrowingStream { continuation in
            let task = Task.detached {
                do {
                    let (response, data) = try self.resource(request)
                    try Task.checkCancellation()
                    continuation.yield(.response(response))
                    continuation.yield(.data(data))
                    continuation.finish()
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// WKWebView 的打印管线与原生 WebPage 共用相同的资源授权规则。
@MainActor
final class PrintResourceHandler: NSObject, WKURLSchemeHandler {
    let resources: LocalResources
    private var tasks: [ObjectIdentifier: Task<Void, Never>] = [:]

    init(resources: LocalResources) { self.resources = resources }

    func webView(_ webView: WKWebView, start urlSchemeTask: any WKURLSchemeTask) {
        let key = ObjectIdentifier(urlSchemeTask)
        let request = urlSchemeTask.request
        tasks[key] = Task {
            defer { tasks[key] = nil }
            do {
                for try await result in resources.reply(for: request) {
                    try Task.checkCancellation()
                    switch result {
                    case .response(let response): urlSchemeTask.didReceive(response)
                    case .data(let data): urlSchemeTask.didReceive(data)
                    @unknown default: throw URLError(.cannotDecodeContentData)
                    }
                }
                if !Task.isCancelled { urlSchemeTask.didFinish() }
            } catch {
                if !Task.isCancelled { urlSchemeTask.didFailWithError(error) }
            }
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: any WKURLSchemeTask) {
        tasks.removeValue(forKey: ObjectIdentifier(urlSchemeTask))?.cancel()
    }
}
