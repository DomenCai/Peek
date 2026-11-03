import Foundation

/// 侧栏里的一项：目录或文本文件。
struct FileNode: Identifiable, Hashable, Sendable {
    let url: URL
    /// 目录才有；文件为 nil。只包含文本文件和（递归）含文本文件的目录。
    var children: [FileNode]?

    var id: URL { url }
    var name: String { url.lastPathComponent }
    var isDirectory: Bool { children != nil }
}
