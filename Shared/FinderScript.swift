import ApplicationServices
import Foundation

enum FinderScript {
    // NSAppleScript는 스레드 안전하지 않아 하나의 직렬 큐에서만 실행한다
    static let queue = DispatchQueue(label: "com.nunnoo.FinderPresets.script")

    /// paths가 비어 있으면 맨 앞 Finder 창에 적용한다. 파일 경로는 그 파일이 든 폴더로 바꿔 적용한다.
    static func apply(_ preset: Preset, to paths: [String]) -> String? {
        if let error = requireAccessibility() { return error }
        let calls = paths.isEmpty
            ? [frontTarget, "applyPreset(t)"]
            : paths.map { "applyPreset((POSIX file \(quoted($0))) as alias)" }
        return run(helpers + applyHandler(preset) + calls.joined(separator: "\n"), op: "AP").error
    }

    /// 그 폴더를 보여 주는 Finder 창을 상위 폴더로 옮긴다. 그런 창이 없으면(데스크탑을 우클릭한 경우) 상위 폴더를 새 창으로 연다.
    static func goUp(from path: String) -> String? {
        // 한글 경로는 Finder 확장이 넘긴 값과 창 경로의 유니코드 정규화(NFD/NFC)가 달라 AppleScript에서 비교하면 어긋난다.
        // 창 경로를 받아 와 정규화한 뒤 Swift에서 비교한다.
        let listed = run("""
        tell application "Finder"
            set out to {}
            repeat with i from 1 to count of Finder windows
                try
                    set end of out to POSIX path of ((target of Finder window i) as alias)
                on error
                    set end of out to ""
                end try
            end repeat
            return out
        end tell
        """, op: "UP")
        if let error = listed.error { return error }
        func normalized(_ p: String) -> String {
            let s = p.precomposedStringWithCanonicalMapping
            return s.count > 1 && s.hasSuffix("/") ? String(s.dropLast()) : s
        }
        let windows = (0..<(listed.descriptor?.numberOfItems ?? 0)).map { listed.descriptor?.atIndex($0 + 1)?.stringValue ?? "" }
        let index = windows.firstIndex { normalized($0) == normalized(path) }.map { $0 + 1 } ?? 0
        return run("""
        set f to (POSIX file \(quoted(path))) as alias
        tell application "Finder"
            if class of item (f as text) is disk then error "\(L("디스크 맨 위 폴더에는 상위 폴더가 없습니다.", "The top folder of a disk has no parent folder."))" number \(expectedError)
            set p to container of item (f as text)
            if \(index) > 0 then
                set target of Finder window \(index) to p
            else
                open p
            end if
        end tell
        """, op: "UP").error
    }

    /// path(파일이면 그 파일이 든 폴더)와 그 상위 폴더의 경로를 돌려준다. 앱은 샌드박스 안이라 항목 종류를 Finder에 묻는다.
    static func folderAndParent(of path: String) -> Result<(folder: String, parent: String), ScriptError> {
        let source = helpers + """
        set f to folderOf((POSIX file \(quoted(path))) as alias)
        tell application "Finder"
            if class of item (f as text) is disk then error "\(L("디스크 맨 위 폴더에는 상위 폴더가 없습니다.", "The top folder of a disk has no parent folder."))" number \(expectedError)
            set p to (container of item (f as text)) as alias
        end tell
        return {POSIX path of f, POSIX path of p}
        """
        let result = run(source, op: "MP")
        if let error = result.error { return .failure(ScriptError(message: error)) }
        guard let d = result.descriptor, d.numberOfItems == 2,
              let folder = d.atIndex(1)?.stringValue, let parent = d.atIndex(2)?.stringValue
        else { return .failure(ScriptError(message: unexpected(L("상위 폴더를 찾지 못했습니다.", "Couldn't find the parent folder."), code: "MP/RESULT"))) }
        return .success((folder, parent))
    }

    /// path 폴더(nil이면 맨 앞 Finder 창)의 보기 설정을 읽어 그 폴더 이름을 붙인 새 프리셋으로 돌려준다.
    /// 다른 폴더에 그대로 옮길 때는 snapsIconSize를 끄고 아이콘 크기를 단계에 맞추지 않는다.
    static func read(path: String?, snapsIconSize: Bool = true) -> Result<Preset, ScriptError> {
        if let error = requireAccessibility() { return .failure(ScriptError(message: error)) }
        let call = path.map { "return readPreset((POSIX file \(quoted($0))) as alias)" }
            ?? frontTarget + "\nreturn readPreset(t)"
        let result = run(helpers + readHandler + call, op: "RD")
        if let error = result.error { return .failure(ScriptError(message: error)) }
        guard let d = result.descriptor, d.numberOfItems >= 17 else {
            return .failure(ScriptError(message: unexpected(L("Finder 창 설정을 읽지 못했습니다.", "Couldn't read the Finder window settings."), code: "RD/RESULT")))
        }
        func string(_ i: Int) -> String { d.atIndex(i)?.stringValue ?? "" }
        func int(_ i: Int) -> Int { Int(d.atIndex(i)?.int32Value ?? 0) }
        func bool(_ i: Int) -> Bool { d.atIndex(i)?.booleanValue ?? false }

        var p = Preset(name: string(1))
        p.viewStyle = ViewStyle(rawValue: string(2)) ?? p.viewStyle
        p.sortKey = SortKey.allCases.first { $0.menuNames.contains(string(3)) } ?? p.sortKey
        p.iconSize = snapsIconSize ? Preset.snappedIconSize(int(4)) : int(4)
        p.iconTextSize = int(5)
        p.labelOnRight = bool(6)
        p.showsItemInfo = bool(7)
        p.showsIconPreview = bool(8)
        p.listLargeIcons = bool(9)
        p.listTextSize = int(10)
        p.calculatesFolderSizes = bool(11)
        p.usesRelativeDates = bool(12)
        p.listShowsIconPreview = bool(13)
        p.columnTextSize = int(14)
        p.columnShowsIcon = bool(15)
        p.columnShowsIconPreview = bool(16)
        p.showsPreviewColumn = bool(17)
        return .success(p)
    }

    /// 각 경로(파일이면 그 폴더)와 그 아래 모든 하위 폴더의 경로. 샌드박스 안에서는 폴더를 직접 훑을 수 없어 Finder에 묻는다.
    static func withSubfolders(_ paths: [String]) -> Result<[String], ScriptError> {
        let calls = paths.map { "set end of out to treeOf((POSIX file \(quoted($0))) as alias)" }
        let source = helpers + """
        on treeOf(t)
            set t to folderOf(t)
            set out to {POSIX path of t}
            tell application "Finder"
                set subs to folders of entire contents of folder (t as text)
                -- 하위 폴더가 하나면 목록이 아닌 항목 하나가 돌아온다
                if class of subs is not list then set subs to {subs}
                repeat with f in subs
                    set end of out to POSIX path of (f as alias)
                end repeat
            end tell
            return out
        end treeOf

        set out to {}
        \(calls.joined(separator: "\n"))
        return out
        """
        let result = run(source, op: "SF")
        if let error = result.error { return .failure(ScriptError(message: error)) }
        guard let d = result.descriptor else { return .success([]) }
        var found: [String] = []
        for i in 0..<d.numberOfItems {
            guard let tree = d.atIndex(i + 1) else { continue }
            for j in 0..<tree.numberOfItems {
                if let path = tree.atIndex(j + 1)?.stringValue, !found.contains(path) { found.append(path) }
            }
        }
        return .success(found)
    }

    /// Finder 메뉴를 누르려면 앱에 손쉬운 사용 권한(macOS 27부터 "기기 제어 및 데이터 접근")이 있어야 한다.
    /// 없으면 macOS 권한 요청 창을 띄운다.
    private static func requireAccessibility() -> String? {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if AXIsProcessTrustedWithOptions(options) { return nil }
        return L("Finder를 조작할 권한이 필요합니다. 시스템 설정 → 개인정보 보호 및 보안 → 기기 제어 및 데이터 접근(이전 macOS에서는 손쉬운 사용)에서 FinderPresets를 켠 뒤 다시 시도하세요.",
                 "Permission to control Finder is required. Turn on FinderPresets in System Settings → Privacy & Security → Device Control and Data Access (Accessibility on earlier macOS), then try again.")
    }

    struct ScriptError: Error {
        let message: String
    }

    // MARK: - 스크립트

    // 창이 없거나 최근 항목처럼 폴더가 아닌 곳을 보여 주면 AppleScript 원문 대신 이유를 알려 준다
    private static var frontTarget: String { """
    tell application "Finder"
        if (count Finder windows) is 0 then error "\(L("열린 Finder 창이 없습니다. 폴더를 Finder 창으로 연 뒤 다시 시도해 주세요.", "No Finder window is open. Open a folder in a Finder window and try again."))" number \(expectedError)
        try
            set t to (target of Finder window 1) as alias
        on error
            error "\(L("맨 앞 Finder 창이 폴더를 보여 주고 있지 않습니다. 최근 항목, AirDrop 같은 곳이 아닌 폴더를 열어 주세요.", "The frontmost Finder window isn't showing a folder. Open a folder instead of a location like Recents or AirDrop."))" number \(expectedError)
        end try
    end tell
    """ }

    // 오류 문구가 그때의 앱 언어를 따르도록 매번 만든다
    private static var helpers: String { """
    on folderOf(t)
        tell application "Finder"
            if class of item (t as text) is not in {folder, disk} then set t to (container of item (t as text)) as alias
        end tell
        return t
    end folderOf

    -- 폴더를 보여주는 창과, 그 창을 이번에 열었는지를 돌려준다.
    -- 닫힌 폴더는 일부 설정이 저장되지 않아 잠깐 열어서 다룬다.
    on windowFor(t)
        tell application "Finder"
            set targetPath to POSIX path of t
            -- repeat with w in Finder windows는 target을 alias로 바꾸지 못해 인덱스로 돈다
            repeat with i from 1 to count of Finder windows
                try
                    if POSIX path of ((target of Finder window i) as alias) is targetPath then
                        return {Finder window id (id of Finder window i), false}
                    end if
                end try
            end repeat
            open t
            delay 1
            return {Finder window id (id of Finder window 1), true}
        end tell
    end windowFor

    -- 메뉴 막대 순서(Apple, Finder, 파일, 편집, 보기)는 macOS 언어와 관계없다
    on viewMenu()
        tell application "System Events" to tell process "Finder"
            return menu 1 of menu bar item 5 of menu bar 1
        end tell
    end viewMenu

    -- 보기 메뉴는 맨 앞 창에 적용되므로 대상 창을 앞으로 가져온다.
    -- 그룹을 쓰는 폴더에서는 정렬 메뉴 이름이 "다음으로 그룹 정렬"로 바뀐다.
    on sortMenu(cw)
        tell application "Finder"
            activate
            set index of cw to 1
        end tell
        delay 0.3
        set vm to viewMenu()
        tell application "System Events"
            repeat with n in {"다음으로 정렬", "Sort By", "다음으로 그룹 정렬", "Sort Groups By"}
                if exists menu item (contents of n) of vm then return menu 1 of menu item (contents of n) of vm
            end repeat
        end tell
        error "\(L("Finder 보기 메뉴에서 정렬 항목을 찾지 못했습니다. macOS 언어가 한국어나 영어인지 확인하세요.", "Couldn't find Sort By in Finder's View menu. Make sure the macOS language is Korean or English."))" number \(expectedError)
    end sortMenu

    on clickFirst(m, names)
        tell application "System Events"
            repeat with n in names
                if exists menu item (contents of n) of m then
                    click menu item (contents of n) of m
                    return
                end if
            end repeat
        end tell
    end clickFirst

    -- 보기 옵션의 "항상 ○○ 보기로 열기"가 꺼진 폴더는 보기 방식과 정렬을 기억하지 않고
    -- 마지막에 쓴 보기를 따라가므로 켠다. AppleScript로는 바꿀 수 없어 보기 옵션 창을 직접 다룬다.
    -- 목록 보기에서 정렬한 열이 숨겨져 있으면 다시 열 때 이름순으로 돌아가므로 그 열도 켠다.
    -- 대상 창이 맨 앞에 있어야 한다. "항상 ○○ 보기로 열기"를 이번에 켰는지를 돌려준다.
    on keepPerFolder(sortNames)
        set vm to viewMenu()
        tell application "System Events" to tell process "Finder"
            -- "보기 옵션" 항목은 언어와 관계없이 단축키 ⌘J로 찾는다. Finder가 보기 옵션을 이미 연 것으로 여겨
            -- 누르면 오히려 닫히는 경우가 있어, 창이 보일 때까지 최대 두 번 누른다.
            repeat 2 times
                if exists (first window whose subrole is "AXSystemFloatingWindow") then exit repeat
                repeat with mi in menu items of vm
                    try
                        if value of attribute "AXMenuItemCmdChar" of mi is "J" then
                            click mi
                            exit repeat
                        end if
                    end try
                end repeat
                delay 0.5
            end repeat
            set panel to first window whose subrole is "AXSystemFloatingWindow"
            -- 보기 방식과 관계없이 첫 체크박스가 "항상 ○○ 보기로 열기"다
            set box to checkbox 1 of panel
            set toggled to (value of box is 0)
            if toggled then click box
            -- 열 체크박스는 그룹 안에 있어 전체를 뒤진다
            set els to entire contents of panel
            repeat with i from 1 to count of els
                -- 창 내용이 바뀌는 중이면 사라진 요소를 만나 오류가 나므로 건너뛴다
                try
                    set el to item i of els
                    if role of el is "AXCheckBox" and sortNames contains (name of el) then
                        if value of el is 0 then click el
                        exit repeat
                    end if
                end try
            end repeat
            click (first button of panel whose subrole is "AXCloseButton")
        end tell
        return toggled
    end keepPerFolder

    -- 바로 닫으면 Finder가 설정을 저장하기 전에 버리는 경우가 있다
    on finish(cw, openedHere)
        if openedHere then
            delay 1.5
            tell application "Finder" to close cw
        end if
    end finish


    """ }

    private static func applyHandler(_ p: Preset) -> String {
        let sortNames = "{" + p.sortKey.menuNames.map(quoted).joined(separator: ", ") + "}"
        let options = """
            tell application "Finder"
                tell list view options of cw
                    set icon size to \(p.listLargeIcons ? "large icon" : "small icon")
                    set text size to \(p.listTextSize)
                    set calculates folder sizes to \(p.calculatesFolderSizes)
                    set uses relative dates to \(p.usesRelativeDates)
                    set shows icon preview to \(p.listShowsIconPreview)
                end tell
                tell icon view options of cw
                    set icon size to \(p.iconSize)
                    set text size to \(p.iconTextSize)
                    set label position to \(p.labelOnRight ? "right" : "bottom")
                    set shows item info to \(p.showsItemInfo)
                    set shows icon preview to \(p.showsIconPreview)
                end tell
                tell column view options of cw
                    set text size to \(p.columnTextSize)
                    set shows icon to \(p.columnShowsIcon)
                    set shows icon preview to \(p.columnShowsIconPreview)
                    set shows preview column to \(p.showsPreviewColumn)
                end tell
            end tell
        """
        return """
        on applyPreset(t)
            set t to folderOf(t)
            set {cw, openedHere} to windowFor(t)
            tell application "Finder"
                set viewChanged to (current view of cw is not \(p.viewStyle.term))
                set current view of cw to \(p.viewStyle.term)
            end tell
            set m to sortMenu(cw)
            -- 정렬할 열이 켜져 있어야 정렬이 저장되므로 보기 옵션을 정렬보다 먼저 다룬다
            set toggled to keepPerFolder(\(sortNames))
            -- 없음·자동 격자 정렬은 아이콘 보기에만 있어 다른 보기에서는 건너뛴다
            clickFirst(m, \(sortNames))
            -- 메뉴 정렬이 그 전에 AppleScript로 바꾼 값을 되돌리는 경우가 있어 값은 정렬 뒤에 넣는다
            \(options)
            finish(cw, openedHere)
            -- "항상 ○○ 보기로 열기"를 이번에 켰거나 보기 방식을 바꾼 창에서는 Finder가 AppleScript로
            -- 바꾼 값을 저장하지 않아 한 번 더 적용한다. 두 번째에는 둘 다 그대로라 다시 돌지 않는다.
            if toggled or viewChanged then applyPreset(t)
        end applyPreset


        """
    }

    private static let readHandler = """
    on readPreset(t)
        set t to folderOf(t)
        set {cw, openedHere} to windowFor(t)
        tell application "Finder"
            set folderName to name of (item (t as text))
            set v to current view of cw
            if v is icon view then
                set viewName to "icon"
            else if v is list view then
                set viewName to "list"
            else if v is column view then
                set viewName to "column"
            else
                set viewName to "gallery"
            end if
            set ivo to icon view options of cw
            set lvo to list view options of cw
            set cvo to column view options of cw
            set values to {icon size of ivo, text size of ivo, (label position of ivo is right), shows item info of ivo, shows icon preview of ivo, ¬
                (icon size of lvo is large icon), text size of lvo, calculates folder sizes of lvo, uses relative dates of lvo, shows icon preview of lvo, ¬
                text size of cvo, shows icon of cvo, shows icon preview of cvo, shows preview column of cvo}
        end tell
        set m to sortMenu(cw)
        set sortName to ""
        tell application "System Events"
            repeat with mi in menu items of m
                if value of attribute "AXMenuItemMarkChar" of mi is "✓" then set sortName to name of mi
            end repeat
        end tell
        finish(cw, openedHere)
        return {folderName, viewName, sortName} & values
    end readPreset


    """

    private static func quoted(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    // MARK: - 오류

    /// 스크립트에서 안내 문구로 일부러 낸 오류의 번호. 이 번호가 아닌 오류는 예기치 않은 오류로 보고 오류 코드를 붙인다.
    private static let expectedError = 9000
    private static var codeLabel: String { L("오류 코드", "Error code") + ": FP-" }

    /// 예기치 않은 오류에 오류 코드를 붙인다. 코드는 작업(AP 적용, RD 읽기, MP 상위 폴더와 일치, UP 상위 폴더로 이동,
    /// SF 하위 폴더 찾기) / AppleScript 오류 번호 / 오류가 난 스크립트 줄 번호이다.
    static func unexpected(_ message: String, code: String) -> String {
        message + "\n\n" + codeLabel + code
    }

    /// 오류 코드가 붙은 예기치 않은 오류인지. 이때만 GitHub에 보고 버튼을 띄운다.
    static func isUnexpected(_ message: String) -> Bool {
        message.contains(codeLabel)
    }

    private static func run(_ source: String, op: String) -> (descriptor: NSAppleEventDescriptor?, error: String?) {
        var info: NSDictionary?
        guard let script = NSAppleScript(source: source) else {
            return (nil, unexpected(L("스크립트를 만들지 못했습니다.", "Couldn't create the script."), code: "\(op)/INIT"))
        }
        let result = script.executeAndReturnError(&info)
        guard let info else { return (result, nil) }
        let message = info[NSAppleScript.errorMessage] as? String ?? "\(info)"
        let number = info[NSAppleScript.errorNumber] as? Int ?? 0
        if number == expectedError { return (nil, message) }
        // 같은 버전의 소스에서 어느 줄인지 찾을 수 있도록 오류 위치를 줄 번호로 바꿔 넣는다
        var code = "\(op)/\(number)"
        if let range = (info[NSAppleScript.errorRange] as? NSValue)?.rangeValue, range.location <= (source as NSString).length {
            code += "/L\((source as NSString).substring(to: range.location).components(separatedBy: "\n").count)"
        }
        return (nil, unexpected(message, code: code))
    }
}
