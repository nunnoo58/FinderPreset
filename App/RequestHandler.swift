import AppKit
import os

extension Notification.Name {
    static let presetsChanged = Notification.Name("FinderPresetsChanged")
}

/// Finder 확장이 보낸 요청(finderpresets://apply, matchParent, goUp, save)을 처리한다.
/// Finder 조작에 필요한 권한(자동화, 기기 제어 및 데이터 접근)을 앱 하나만 받도록 확장은 요청만 보낸다.
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// ContentView가 나타날 때 SwiftUI의 openWindow를 넘겨준다
    static var openMainWindow: (() -> Void)?
    /// 요청 처리용으로 실행된 동안에는 창을 보이지 않는다. 창이 요청보다 늦게 만들어지면 ContentView가 이 값을 보고 닫는다.
    static var hidingForRequest = false

    private var launchedForRequest = false
    private var pending = 0
    private let launchedAt = Date()

    /// 실행 직후에 들어온 적용·저장 요청이면 요청 때문에 실행된 것으로 보고, 창을 띄우지 않고 처리가 끝나면 종료한다.
    /// "프리셋 편집…"이나 Dock으로 실행되면 요청이 오지 않아 창이 그대로 뜬다.
    private func beginRequestOnlyModeIfJustLaunched() {
        guard !launchedForRequest, Date().timeIntervalSince(launchedAt) < 3 else { return }
        launchedForRequest = true
        Self.hidingForRequest = true
        // SwiftUI가 만드는 창은 요청을 받은 뒤에 나타날 수 있어, 나타날 때마다 닫는다
        NotificationCenter.default.addObserver(forName: NSApplication.didUpdateNotification, object: nil, queue: .main) { _ in
            guard Self.hidingForRequest else { return }
            if NSApp.windows.contains(where: { $0.canBecomeMain && $0.isVisible }) { Self.closeMainWindows() }
        }
    }

    // 창이 하나뿐인 SwiftUI 앱은 마지막 창이 사라지면 종료하는데, 요청을 처리하려고 창을 숨겼을 때도 꺼지므로 막는다.
    // 요청 때문에 실행된 경우에는 처리가 끝난 뒤 직접 종료한다.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    // 요청 처리용으로 실행된 앱을 Dock 아이콘이나 "프리셋 편집…"으로 다시 열면 창을 띄우고, 처리가 끝나도 종료하지 않는다
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // 대화 상자를 띄우려고 앱을 앞으로 가져올 때도 다시 열기가 와서, 요청을 처리하는 동안에는 창을 열지 않는다
        if pending > 0 { return false }
        if !flag { showMainWindow() }
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        urls.forEach(handle)
    }

    private func handle(_ url: URL) {
        guard url.scheme == "finderpresets" else { return }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let paths = items.filter { $0.name == "path" }.compactMap(\.value)

        switch url.host {
        case "apply":
            guard let id = items.first(where: { $0.name == "preset" })?.value.flatMap(UUID.init(uuidString:)),
                  let preset = PresetStore.load().first(where: { $0.id == id }),
                  !paths.isEmpty
            else { return }
            let recursive = items.contains { $0.name == "recursive" && $0.value == "1" }
            run {
                var targets = paths
                // 상속은 지금 있는 하위 폴더에 한 번 복사하는 것이고, 나중에 만든 폴더는 따르지 않는다
                if recursive {
                    switch FinderScript.withSubfolders(paths) {
                    case .success(let all): targets = all
                    case .failure(let error): return Dialogs.showError(error.message)
                    }
                }
                // 폴더마다 창을 열고 닫아 오래 걸리므로 1분이 넘을 것 같으면 먼저 묻는다
                if targets.count * Dialogs.secondsPerFolder > 60, !Dialogs.confirm(count: targets.count) { return }
                // 여러 폴더면 진행 창을 띄우고, 진행 상황을 알 수 있도록 폴더마다 따로 적용한다
                let progress = targets.count > 1 ? ProgressPanel.show(total: targets.count) : nil
                var failure: String?
                for (done, target) in targets.enumerated() {
                    if progress?.isCancelled == true { break }
                    progress?.update(done: done)
                    failure = FinderScript.apply(preset, to: [target])
                    if failure != nil { break }
                }
                progress?.close()
                if let failure { Dialogs.showError(failure) }
            }

        case "matchParent":
            guard !paths.isEmpty else { return }
            run {
                // 파일을 우클릭했으면 그 파일이 든 폴더를 상위 폴더에 맞춘다
                for path in paths {
                    switch FinderScript.folderAndParent(of: path).flatMap({ pair in
                        FinderScript.read(path: pair.parent, snapsIconSize: false).map { (pair.folder, $0) }
                    }) {
                    case .success(let (folder, preset)):
                        if let error = FinderScript.apply(preset, to: [folder]) { return Dialogs.showError(error) }
                    case .failure(let error):
                        return Dialogs.showError(error.message)
                    }
                }
            }

        case "goUp":
            guard let path = paths.first else { return }
            run {
                if let error = FinderScript.goUp(from: path) { Dialogs.showError(error) }
            }

        case "save":
            guard let path = paths.first else { return }
            run {
                switch FinderScript.read(path: path) {
                case .success(var preset):
                    guard let name = Dialogs.askName(defaultName: preset.name) else { return }
                    preset.name = name
                    var presets = PresetStore.load()
                    presets.append(preset)
                    PresetStore.save(presets)
                    DispatchQueue.main.async { NotificationCenter.default.post(name: .presetsChanged, object: nil) }
                case .failure(let error):
                    Dialogs.showError(error.message)
                }
            }

        default:
            showMainWindow()
        }
    }

    private func run(_ work: @escaping () -> Void) {
        beginRequestOnlyModeIfJustLaunched()
        if launchedForRequest { Self.closeMainWindows() }
        pending += 1
        FinderScript.queue.async {
            work()
            DispatchQueue.main.async {
                self.pending -= 1
                if self.launchedForRequest, self.pending == 0 { NSApp.terminate(nil) }
            }
        }
    }

    // 숨기기(orderOut)만 하면 앱을 앞으로 가져올 때 다시 나타나서 닫는다. 앱은 마지막 창이 닫혀도 종료하지 않는다.
    static func closeMainWindows() {
        NSApp.windows.filter(\.canBecomeMain).forEach { $0.close() }
    }

    private func showMainWindow() {
        launchedForRequest = false
        Self.hidingForRequest = false
        NSApp.activate(ignoringOtherApps: true)
        // 창이 남아 있으면 앞으로 가져오고, 닫혔으면 SwiftUI로 다시 연다
        let windows = NSApp.windows.filter(\.canBecomeMain)
        if windows.isEmpty {
            Self.openMainWindow?()
        } else {
            windows.forEach { $0.makeKeyAndOrderFront(nil) }
        }
    }
}

/// 스크립트 큐에서 불러 메인 스레드에서 띄우는 대화 상자
enum Dialogs {
    private static func onMain<T>(_ body: () -> T) -> T {
        Thread.isMainThread ? body() : DispatchQueue.main.sync(execute: body)
    }

    /// 스크립트가 Finder를 앞으로 가져온 뒤라 일반 activate로는 앱이 앞으로 오지 않아 System Events로 가져온다
    private static func bringToFront() {
        NSApp.activate(ignoringOtherApps: true)
        let pid = ProcessInfo.processInfo.processIdentifier
        NSAppleScript(source: "tell application \"System Events\" to set frontmost of (first process whose unix id is \(pid)) to true")?
            .executeAndReturnError(nil)
    }

    static func askName(defaultName: String) -> String? {
        onMain {
            let alert = NSAlert()
            alert.messageText = L("현재 보기를 프리셋으로 저장", "Save Current View as Preset")
            alert.informativeText = L("프리셋 이름을 입력하세요.", "Enter a name for the preset.")
            alert.addButton(withTitle: L("저장", "Save"))
            alert.addButton(withTitle: L("취소", "Cancel"))
            let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
            field.stringValue = defaultName
            alert.accessoryView = field
            alert.window.initialFirstResponder = field
            bringToFront()
            guard alert.runModal() == .alertFirstButtonReturn else { return nil }
            let name = field.stringValue.trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? defaultName : name
        }
    }

    /// 보기 방식이 바뀌는 폴더는 두 번 적용해 폴더당 약 9.6초가 걸린다(2026-12-01 측정)
    static let secondsPerFolder = 10

    static func duration(_ seconds: Int) -> String {
        let m = seconds / 60, s = seconds % 60
        if m == 0 { return L("\(s)초", "\(s) sec") }
        return s == 0 ? L("\(m)분", "\(m) min") : L("\(m)분 \(s)초", "\(m) min \(s) sec")
    }

    static func confirm(count: Int) -> Bool {
        onMain {
            let alert = NSAlert()
            let time = duration(count * secondsPerFolder)
            alert.messageText = L("폴더 \(count)개에 적용할까요?", "Apply to \(count) folders?")
            alert.informativeText = L("폴더마다 창을 열어 적용하므로 약 \(time) 걸립니다. 그동안 Finder를 조작하지 마세요.",
                                      "Each folder is opened in a window to apply the preset, so this takes about \(time). Don't use Finder in the meantime.")
            alert.addButton(withTitle: L("적용", "Apply"))
            alert.addButton(withTitle: L("취소", "Cancel"))
            bringToFront()
            return alert.runModal() == .alertFirstButtonReturn
        }
    }

    static func showError(_ message: String) {
        // 대화 상자를 닫은 뒤에도 문구를 확인할 수 있도록 시스템 로그에 남긴다
        // NSLog는 통합 로그에 남지 않아 Logger로 남기고, 문구가 <private>로 가려지지 않도록 public으로 둔다
        Logger(subsystem: "com.nunnoo.FinderPresets", category: "error").error("FinderPresets error: \(message, privacy: .public)")
        onMain {
            let alert = NSAlert()
            alert.messageText = L("Finder 프리셋 오류", "Finder Presets Error")
            alert.informativeText = message
            alert.addButton(withTitle: L("확인", "OK"))
            // 안내 문구로 낸 오류는 사용자가 해결할 수 있어, 예기치 않은 오류에만 보고 버튼을 둔다
            if FinderScript.isUnexpected(message) { alert.addButton(withTitle: L("GitHub에 보고", "Report on GitHub")) }
            bringToFront()
            if alert.runModal() == .alertSecondButtonReturn { reportOnGitHub(message) }
        }
    }

    /// 앱 버전, macOS 버전, 오류 문구를 채운 새 이슈 화면을 브라우저로 연다. 사용자가 확인하고 직접 제출한다.
    static func reportOnGitHub(_ message: String) {
        let info = Bundle.main.infoDictionary
        let app = "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        let body = L("""
            ### 오류 문구
            ```
            \(message)
            ```

            ### 무엇을 하다가 났는지
            (예: 우클릭 → 하위 폴더까지 적용, 폴더 약 30개)

            ### 환경
            - Finder 프리셋 \(app)
            - macOS \(os)
            """, """
            ### Error message
            ```
            \(message)
            ```

            ### What you were doing
            (e.g. right-click → Apply to Subfolders, about 30 folders)

            ### Environment
            - Finder Presets \(app)
            - macOS \(os)
            """)
        var components = URLComponents(string: "https://github.com/nunnoo58/FinderPreset/issues/new")!
        components.queryItems = [URLQueryItem(name: "title", value: L("오류: ", "Error: ") + (message.components(separatedBy: "\n").first ?? "").prefix(60)),
                                 URLQueryItem(name: "body", value: body)]
        if let url = components.url { NSWorkspace.shared.open(url) }
    }
}

/// 여러 폴더에 적용하는 동안 띄우는 진행 창. 스크립트 큐에서 부르고, 화면은 메인 스레드에서 다룬다.
final class ProgressPanel: NSObject {
    private let total: Int
    private let startedAt = Date()
    private let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 360, height: 90),
                                styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
    private let bar = NSProgressIndicator()
    private let label = NSTextField(labelWithString: "")
    private var cancelled = false

    static func show(total: Int) -> ProgressPanel {
        DispatchQueue.main.sync { ProgressPanel(total: total) }
    }

    private init(total: Int) {
        self.total = total
        super.init()
        panel.title = L("Finder 프리셋", "Finder Presets")
        panel.isReleasedWhenClosed = false
        // 스크립트가 Finder를 맨 앞으로 가져와도 보이도록 띄워 두고, 앱이 비활성이어도 숨기지 않는다
        panel.level = .floating
        panel.hidesOnDeactivate = false

        bar.isIndeterminate = false
        bar.maxValue = Double(total)
        bar.widthAnchor.constraint(equalToConstant: 240).isActive = true
        let cancel = NSButton(title: L("취소", "Cancel"), target: self, action: #selector(cancelTapped(_:)))
        let stack = NSStackView(views: [label, NSStackView(views: [bar, cancel])])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 20, bottom: 16, right: 20)
        panel.contentView = stack

        render(done: 0)
        panel.center()
        panel.orderFrontRegardless()
    }

    var isCancelled: Bool { DispatchQueue.main.sync { cancelled } }

    func update(done: Int) {
        DispatchQueue.main.async { self.render(done: done) }
    }

    func close() {
        DispatchQueue.main.sync { panel.close() }
    }

    private func render(done: Int) {
        guard !cancelled else { return }
        bar.doubleValue = Double(done)
        // 처음에는 폴더당 10초로, 하나라도 끝나면 지금까지 걸린 시간으로 남은 시간을 어림한다
        let perFolder = done == 0 ? Double(Dialogs.secondsPerFolder) : Date().timeIntervalSince(startedAt) / Double(done)
        let remaining = Int((perFolder * Double(total - done) / 10).rounded(.up)) * 10
        label.stringValue = L("폴더 \(done + 1)/\(total) 적용 중 · 남은 시간 약 \(Dialogs.duration(remaining))",
                              "Applying folder \(done + 1) of \(total) · about \(Dialogs.duration(remaining)) left")
    }

    // 폴더를 적용하는 도중에 멈추면 Finder 창이 열린 채 남으므로 지금 폴더까지 마치고 멈춘다
    @objc private func cancelTapped(_ sender: NSButton) {
        cancelled = true
        sender.isEnabled = false
        label.stringValue = L("지금 폴더까지 적용하고 멈추는 중…", "Stopping after the current folder…")
    }
}
