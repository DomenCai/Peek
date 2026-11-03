import SwiftUI

/// 侧栏：根目录名 + 上一级按钮 + 可展开文件树。
struct SidebarView: View {
    let workspace: Workspace

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text(workspace.root.lastPathComponent)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
                Button("上一级", systemImage: "arrow.up") { workspace.goUp() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.inkSecondary)
                    .disabled(!workspace.canGoUp)
                    .help("上一级目录")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            ScrollView {
                LazyVStack(spacing: 1) {
                    ForEach(workspace.tree) { node in
                        NodeRow(workspace: workspace, node: node, depth: 0)
                    }
                }
                .padding(.horizontal, 6)
            }
        }
        .background(Theme.paper)
    }
}

private struct NodeRow: View {
    let workspace: Workspace
    let node: FileNode
    let depth: Int
    @State private var expanded = false

    private var selected: Bool { workspace.currentFile == node.url }

    var body: some View {
        Button {
            if node.isDirectory { expanded.toggle() } else { workspace.open(node.url) }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: node.isDirectory ? (expanded ? "chevron.down" : "chevron.right") : "doc.text")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.inkTertiary)
                    .frame(width: 14)
                Text(node.name)
                    .font(.system(size: 12.5))
                    .foregroundStyle(selected ? Theme.inkPrimary : Theme.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
            }
            .padding(.leading, CGFloat(depth) * 12 + 6)
            .padding(.vertical, 4)
            .padding(.trailing, 6)
            .background(selected ? Theme.brand.opacity(0.15) : .clear, in: .rect(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)

        if expanded, let children = node.children {
            ForEach(children) { child in
                NodeRow(workspace: workspace, node: child, depth: depth + 1)
            }
        }
    }
}
