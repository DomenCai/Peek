import PDFKit
import SwiftUI
import UniformTypeIdentifiers

/// PDF 分页预览：连续滚动，底部「取消 / 保存…」。
struct PDFPreviewSheet: View {
    let workspace: Workspace

    var body: some View {
        VStack(spacing: 0) {
            PDFPreviewView(document: workspace.pdfPreview)
            Theme.hairline.frame(height: 1)
            HStack {
                Spacer()
                Button("取消") { workspace.pdfPreview = nil }
                    .keyboardShortcut(.cancelAction)
                Button("保存…", action: save)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(12)
        }
        .frame(width: 720, height: 800)
        .background(Theme.paper)
    }

    private func save() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        let base = workspace.currentFile?.deletingPathExtension().lastPathComponent ?? "导出"
        panel.nameFieldStringValue = base + ".pdf"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try workspace.savePDF(to: url)
            workspace.pdfPreview = nil
        } catch {
            workspace.errorMessage = error.localizedDescription
        }
    }
}

private struct PDFPreviewView: NSViewRepresentable {
    let document: PDFDocument?

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePageContinuous
        view.autoScales = true
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        if view.document !== document { view.document = document }
    }
}
