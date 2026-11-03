import SwiftUI
import WebKit

/// 窗口根视图：侧栏 + hairline + 内容区，全部不透明纸色。
struct WorkspaceWindow: View {
    @Bindable var workspace: Workspace
    @AppStorage(sidebarVisibleKey) private var sidebarVisible = true
    @State private var sidebarWidth: CGFloat = 220
    @AppStorage(Preferences.textFontKey) private var textFont = ""
    @AppStorage(Preferences.codeFontKey) private var codeFont = ""
    @AppStorage(Preferences.textSizeKey) private var textSize = Preferences.defaultTextSize
    @AppStorage(Preferences.codeThemeKey) private var codeTheme = Preferences.CodeTheme.peek

    var body: some View {
        HStack(spacing: 0) {
            if sidebarVisible {
                SidebarView(workspace: workspace)
                    .frame(width: sidebarWidth)
                SidebarDivider(width: $sidebarWidth)
            }
            ContentArea(workspace: workspace)
        }
        .background(Theme.paper)
        .containerBackground(Theme.paper, for: .window)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .navigationTitle(workspace.currentFile?.lastPathComponent ?? workspace.root.lastPathComponent)
        .focusedSceneValue(\.workspace, workspace)
        .onDisappear { workspace.close() }
        // 字体、字号和高亮主题写在渲染出的 HTML 里，改了设置就重新渲染当前文件。
        .onChange(of: textFont) { workspace.render() }
        .onChange(of: codeFont) { workspace.render() }
        .onChange(of: textSize) { workspace.render() }
        .onChange(of: codeTheme) { workspace.render() }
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
