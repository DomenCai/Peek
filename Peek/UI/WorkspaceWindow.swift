import SwiftUI
import WebKit

/// 窗口根视图：侧栏 + hairline + 内容区，全部不透明纸色。还没选目录时显示空窗口引导。
struct WorkspaceWindow: View {
    @Bindable var workspace: Workspace
    @State private var sidebarVisible = UserDefaults.standard.object(forKey: sidebarVisibleKey) as? Bool ?? true
    @State private var sidebarWidth: CGFloat = 220
    @State private var dropTargeted = false
    @AppStorage(Preferences.textFontKey) private var textFont = ""
    @AppStorage(Preferences.codeFontKey) private var codeFont = ""
    @AppStorage(Preferences.textSizeKey) private var textSize = Preferences.defaultTextSize
    @AppStorage(Preferences.codeThemeKey) private var codeTheme = Preferences.CodeTheme.peek
    @AppStorage(Preferences.codeWrapKey) private var codeWrap = false

    var body: some View {
        droppable
            .containerBackground(Theme.paper, for: .window)
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            .navigationTitle(title)
            .focusedSceneValue(\.workspace, workspace)
            .focusedSceneValue(\.sidebarVisible, $sidebarVisible)
            .onChange(of: sidebarVisible) { UserDefaults.standard.set(sidebarVisible, forKey: sidebarVisibleKey) }
            // 字体、字号、高亮主题和代码换行写在渲染出的 HTML 里，改了设置就重新渲染当前文件。
            .onChange(of: textFont) { workspace.render() }
            .onChange(of: codeFont) { workspace.render() }
            .onChange(of: textSize) { workspace.render() }
            .onChange(of: codeTheme) { workspace.render() }
            .onChange(of: codeWrap) { workspace.render() }
            .sheet(isPresented: Binding(
                get: { workspace.pdfPreview != nil },
                set: { if !$0 { workspace.pdfPreview = nil } }
            )) {
                PDFPreviewSheet(workspace: workspace)
            }
            .alert("出错了", isPresented: Binding(
                get: { workspace.errorMessage != nil },
                set: { if !$0 { workspace.errorMessage = nil } }
            )) {
                Button("好") {}
            } message: {
                Text(workspace.errorMessage ?? "")
            }
    }

    private var title: String {
        if let file = workspace.currentFile { return file.lastPathComponent }
        return workspace.root?.lastPathComponent ?? "Peek"
    }

    /// 整个窗口都接受拖入文件夹或文件，拖入时描一圈主色边框。
    private var droppable: some View {
        Group {
            if workspace.root == nil {
                EmptyWindow(workspace: workspace)
            } else {
                layout
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.paper)
        .overlay {
            if dropTargeted {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Theme.brand.opacity(0.6), lineWidth: 2)
                    .padding(4)
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self, action: receive) { dropTargeted = $0 }
    }

    private var layout: some View {
        HStack(spacing: 0) {
            if sidebarVisible {
                HStack(spacing: 0) {
                    SidebarView(workspace: workspace)
                        .frame(width: sidebarWidth)
                    SidebarDivider(width: $sidebarWidth)
                }
                .transition(.move(edge: .leading))
            }
            ContentArea(workspace: workspace)
        }
        .clipped()
        .animation(.snappy(duration: 0.25), value: sidebarVisible)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button(sidebarVisible ? "隐藏侧栏" : "显示侧栏", systemImage: "sidebar.left") {
                    sidebarVisible.toggle()
                }
                .help(sidebarVisible ? "隐藏侧栏" : "显示侧栏")
            }
        }
    }

    private func receive(_ urls: [URL], _ location: CGPoint) -> Bool {
        guard let first = urls.first else { return false }
        workspace.drop(first)
        // 一次拖入多个时，其余的按 Finder 打开的规则分到各自窗口。
        for url in urls.dropFirst() { workspace.openOutsideRoot?(url) }
        return true
    }
}

/// 选一个文件夹作为本窗口的根；从当前根的上一级开始，直接点「打开」就是换到上一级。
@MainActor
func chooseFolder(for workspace: Workspace) {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.message = "选择文件夹"
    panel.directoryURL = workspace.root?.deletingLastPathComponent()
    panel.begin { response in
        if response == .OK, let url = panel.url { workspace.load(url) }
    }
}

private struct EmptyWindow: View {
    let workspace: Workspace

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "folder")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Theme.inkTertiary)
            Button("选择文件夹…") { chooseFolder(for: workspace) }
                .keyboardShortcut(.defaultAction)
            Text("或把文件夹、文件拖到这里")
                .font(.system(size: 12))
                .foregroundStyle(Theme.inkTertiary)
        }
    }
}

/// 1pt 细线，兼作拖动分栏宽度的把手（命中区略宽）。
private struct SidebarDivider: View {
    @Binding var width: CGFloat
    @State private var startWidth: CGFloat?

    var body: some View {
        Theme.hairline
            .frame(width: 1)
            .overlay {
                Color.clear
                    .frame(width: 8)
                    .contentShape(Rectangle())
                    .onHover { inside in
                        if inside { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
                    }
                    .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                        .onChanged { value in
                            let start = startWidth ?? width
                            startWidth = start
                            width = min(max(start + value.translation.width, 160), 480)
                        }
                        .onEnded { _ in startWidth = nil })
            }
    }
}

private struct ContentArea: View {
    @Bindable var workspace: Workspace
    @AppStorage(Preferences.codeFontKey) private var codeFont = ""
    @AppStorage(Preferences.textSizeKey) private var textSize = Preferences.defaultTextSize

    var body: some View {
        Group {
            if workspace.currentFile == nil {
                Text("选择左侧的文件")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.inkTertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if workspace.mode == .preview {
                WebView(workspace.preview.page)
            } else {
                TextEditor(text: $workspace.text)
                    .font(codeFont.isEmpty
                        ? .system(size: Preferences.sourceSize(textSize), design: .monospaced)
                        : .custom(codeFont, size: Preferences.sourceSize(textSize)))
                    .foregroundStyle(Theme.inkPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 12)
            }
        }
        .background(Theme.paper)
        .toolbar {
            if workspace.currentFile != nil {
                ToolbarItem {
                    Picker("模式", selection: $workspace.mode) {
                        Text("预览").tag(Workspace.Mode.preview)
                        Text("源码").tag(Workspace.Mode.source)
                    }
                    .pickerStyle(.segmented)
                }
                ToolbarItem {
                    Button("导出 PDF", systemImage: "arrow.down.doc") {
                        Task { await workspace.exportPDF() }
                    }
                    .disabled(!workspace.isMarkdown)
                }
            }
        }
    }
}
