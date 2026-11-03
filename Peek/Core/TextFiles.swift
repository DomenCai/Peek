import Foundation
import UniformTypeIdentifiers

/// 读写使用同一种编码；不把二进制「修复」成带替换字符的文本。
enum TextFiles {
    static func read(_ url: URL) throws -> (text: String, encoding: String.Encoding) {
        let data = try Data(contentsOf: url)
        guard let decoded = decode(data) else {
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
        return decoded
    }

    static func decode(_ data: Data) -> (text: String, encoding: String.Encoding)? {
        let encoding: String.Encoding
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
            encoding = .utf16
        } else {
            guard !data.contains(0) else { return nil }
            encoding = .utf8
        }
        guard let text = String(data: data, encoding: encoding),
              !text.unicodeScalars.contains(where: { $0.value < 32 && ![9, 10, 12, 13].contains($0.value) }) else { return nil }
        return (text, encoding)
    }

    static func isText(_ url: URL) throws -> Bool {
        if let type = UTType(filenameExtension: url.pathExtension),
           type.conforms(to: .image) || type.conforms(to: .audiovisualContent) || type.conforms(to: .archive) || type.conforms(to: .pdf) {
            return false
        }
        let handle = try FileHandle(forReadingFrom: url)
        let sample = try handle.read(upToCount: 8192) ?? Data()
        try handle.close()
        // 只在采样截断时容忍残缺 UTF-8，不能把短二进制文件裁成空文本。
        for trim in 0...(sample.count == 8192 ? 3 : 0) {
            if decode(sample.dropLast(trim)) != nil { return true }
        }
        return false
    }

    static func contains(_ url: URL, in root: URL) -> Bool {
        let path = url.resolvingSymlinksInPath().standardizedFileURL.path
        let base = root.resolvingSymlinksInPath().standardizedFileURL.path
        return path == base || path.hasPrefix(base == "/" ? "/" : base + "/")
    }

    struct Scan: Sendable {
        var nodes: [FileNode]
        var notice: String?
    }

    static func scan(_ root: URL) -> Scan {
        let ignored: Set<String> = ["node_modules", "DerivedData", "build", "dist", "vendor", "Pods", "Library"]
        let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .isPackageKey]
        var remaining = 12_000
        var limited = false
        var failed = false
        func walk(_ directory: URL, depth: Int) -> [FileNode] {
            guard !Task.isCancelled else { return [] }
            guard depth < 12, remaining > 0 else { limited = true; return [] }
            var result: [FileNode] = []
            // Enumerator 是惰性的；单层数十万个文件也不会先分配完整数组。
            guard FileManager.default.isReadableFile(atPath: directory.path) else { failed = true; return [] }
            do {
                guard let entries = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: keys,
                    options: [.skipsHiddenFiles, .skipsSubdirectoryDescendants, .skipsPackageDescendants]) else {
                    failed = true
                    return []
                }
                for case let url as URL in entries {
                    guard remaining > 0, !Task.isCancelled else { limited = true; break }
                    remaining -= 1
                    let values = try url.resourceValues(forKeys: Set(keys))
                    guard values.isSymbolicLink != true, values.isPackage != true else { continue }
                    if values.isDirectory == true {
                        guard !ignored.contains(url.lastPathComponent) else { continue }
                        let children = walk(url, depth: depth + 1)
                        if !children.isEmpty { result.append(FileNode(url: url, children: children)) }
                    } else if values.isRegularFile == true {
                        do {
                            if try isText(url) { result.append(FileNode(url: url, children: nil)) }
                        } catch { failed = true }
                    }
                }
            } catch { failed = true }
            return result.sorted {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
        }
        let nodes = walk(root, depth: 0)
        let notice = limited ? "目录较大，侧栏仅扫描前 12,000 项、最多 12 层；可打开更具体的目录。" :
            (failed ? "部分目录无法读取，侧栏已跳过这些目录。" : nil)
        return Scan(nodes: nodes, notice: notice)
    }
}
