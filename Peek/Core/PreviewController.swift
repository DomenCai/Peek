import Foundation
import Observation
import WebKit

/// 持有预览用的 `WebPage`。重新渲染时保持滚动位置。
@MainActor @Observable
final class PreviewController {
    let page = WebPage()

    func show(text: String, fileURL: URL) {}
}
