import AppKit
import SwiftUI

@MainActor
final class PeekDelegate: NSObject, NSApplicationDelegate {
    static private(set) var shared: PeekDelegate!
    private var openWindow: OpenWindowAction?
    private var pending: [URL] = []
    private var opening: Set<URL> = []
    private var windows: [ObjectIdentifier: Entry] = [:]
    private var receivedTarget = false
    private var panel: NSOpenPanel?

    private struct Entry {
        let workspace: Workspace
        weak var window: NSWindow?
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

    func applicationDidFinishLaunching(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self, !receivedTarget else { return }
            chooseTarget()
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        receivedTarget = true
        panel?.cancel(nil)
        for url in urls { route(url) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { chooseTarget() }
        return true
    }

    func configure(_ action: OpenWindowAction) {
        openWindow = action
        let queued = pending
        pending.removeAll()
        for url in queued { route(url) }
    }

    func register(_ workspace: Workspace, window: NSWindow) {
        window.isRestorable = false
        window.backgroundColor = NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(red: 30/255, green: 29/255, blue: 27/255, alpha: 1)
                : NSColor(red: 253/255, green: 252/255, blue: 249/255, alpha: 1)
        }
        windows[ObjectIdentifier(window)] = Entry(workspace: workspace, window: window)
        workspace.openOutsideRoot = { [weak self] in self?.route($0) }
        opening.remove(workspace.root)
        // 同一 Finder 事件中的多个同目录文件，在首个窗口注册后再路由。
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
        } else if let openWindow, !opening.contains(root) {
            opening.insert(root)
            // 根目录可以 goUp 改变，窗口身份不能绑定最初的文件 URL。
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
