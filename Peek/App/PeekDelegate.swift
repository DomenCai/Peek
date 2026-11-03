import AppKit
import SwiftUI

@MainActor
final class PeekDelegate: NSObject, NSApplicationDelegate {
    static private(set) var shared: PeekDelegate!
    private var openWindow: OpenWindowAction?
    private var pending: [URL] = []
    private var opening: Set<URL> = []
    private var windows: [ObjectIdentifier: Entry] = [:]
    private var panel: NSOpenPanel?

    private struct Entry {
        let workspace: Workspace
        weak var window: NSWindow?
        let closeGuard: CloseGuard
    }

    override init() {
        super.init()
        Self.shared = self
        NotificationCenter.default.addObserver(self, selector: #selector(windowClosed(_:)), name: NSWindow.willCloseNotification, object: nil)
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        Preferences.apply(Preferences.appearance)
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { route(url) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard !flag else { return true }
        newWindow()
        return false
    }

    func newWindow() {
        openWindow?(id: "workspace")
    }

    func register(_ workspace: Workspace, window: NSWindow, openWindow: OpenWindowAction) {
        self.openWindow = openWindow
        window.isRestorable = false
        window.backgroundColor = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(red: 32/255, green: 32/255, blue: 32/255, alpha: 1)
                : NSColor(red: 253/255, green: 252/255, blue: 249/255, alpha: 1)
        }
        let closeGuard = window.delegate as? CloseGuard ?? CloseGuard(workspace: workspace, original: window.delegate)
        window.delegate = closeGuard
        windows[ObjectIdentifier(window)] = Entry(workspace: workspace, window: window, closeGuard: closeGuard)
        workspace.openOutsideRoot = { [weak self] in self?.route($0) }
        if let root = workspace.root { opening.remove(root) }
        // 启动时 Finder 送来的文件先排队，等首个（空）窗口注册后再路由，正好填进它；
        // 同一 Finder 事件中的多个同目录文件，也在首个窗口注册后再路由。
        let queued = pending
        pending.removeAll()
        for url in queued { route(url) }
    }

    func chooseTarget() {
        guard panel == nil else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        panel.message = "选择文本文件或文件夹"
        self.panel = panel
        panel.begin { [weak self] response in
            guard let self else { return }
            if response == .OK {
                for url in panel.urls { route(url) }
            }
            self.panel = nil
        }
    }

    func route(_ target: URL) {
        guard target.isFileURL else { return }
        let target = target.standardizedFileURL.resolvingSymlinksInPath()
        var directory: ObjCBool = false
        FileManager.default.fileExists(atPath: target.path, isDirectory: &directory)
        let root = directory.boolValue ? target : target.deletingLastPathComponent()
        if let entry = windows.values.first(where: { $0.workspace.root == root && $0.window != nil }) {
            if !directory.boolValue { entry.workspace.open(target) }
            entry.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        } else if let entry = windows.values.first(where: { $0.workspace.root == nil && $0.window != nil }) {
            // 有空窗口就填进去，不另开窗口。
            entry.workspace.load(target)
            entry.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        } else if let openWindow, !opening.contains(root) {
            opening.insert(root)
            // 根目录可以在窗口内重新选择，窗口身份不能绑定最初的文件 URL。
            openWindow(id: "workspace", value: WorkspaceTarget(id: UUID(), url: target))
        } else {
            pending.append(target)
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        for entry in windows.values {
            if !entry.workspace.saveForClosing() { return .terminateCancel }
        }
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        for entry in windows.values { entry.workspace.close() }
    }

    @objc private func windowClosed(_ notification: Notification) {
        guard let window = notification.object as? NSWindow,
              let entry = windows.removeValue(forKey: ObjectIdentifier(window)) else { return }
        entry.workspace.close()
    }
}

/// SwiftUI 没有关窗前的拦截点，willClose 时已无法取消；代理窗口原 delegate，只插入 windowShouldClose，
/// 保存失败（连恢复副本也写不了）时不让窗口关掉，其余消息原样转给 SwiftUI。
private final class CloseGuard: NSObject, NSWindowDelegate {
    let workspace: Workspace
    weak var original: NSWindowDelegate?

    init(workspace: Workspace, original: NSWindowDelegate?) {
        self.workspace = workspace
        self.original = original
    }

    override func responds(to aSelector: Selector!) -> Bool {
        super.responds(to: aSelector) || original?.responds(to: aSelector) == true
    }

    override func forwardingTarget(for aSelector: Selector!) -> Any? { original }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        workspace.saveForClosing() && original?.windowShouldClose?(sender) != false
    }
}
