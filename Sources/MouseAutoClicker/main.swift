import AppKit
import Carbon.HIToolbox
import ApplicationServices

// MARK: - 点击引擎

enum ClickButton {
    case left, right

    var downType: CGEventType { self == .left ? .leftMouseDown : .rightMouseDown }
    var upType: CGEventType { self == .left ? .leftMouseUp : .rightMouseUp }
    var cgButton: CGMouseButton { self == .left ? .left : .right }
    var title: String { self == .left ? "左键" : "右键" }
}

/// 按固定间隔在当前鼠标位置发送鼠标按下/抬起事件。
/// 每次点击前都会重新读取光标位置，因此连点期间鼠标可以自由移动，点哪里就点哪里。
final class ClickEngine {
    private let queue = DispatchQueue(label: "com.mouseautoclicker.app.engine", qos: .userInteractive)
    private let lock = NSLock()
    private let source = CGEventSource(stateID: .hidSystemState)
    private var timer: DispatchSourceTimer?
    private var running = false
    private var button: ClickButton = .left
    private var generation: UInt64 = 0

    func start(button: ClickButton, interval: TimeInterval) {
        stop()
        let iv = max(0.01, interval)
        lock.lock()
        generation &+= 1
        let myGeneration = generation
        self.button = button
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.schedule(deadline: .now() + 0.02, repeating: iv, leeway: .milliseconds(1))
        t.setEventHandler { [weak self] in
            guard let self = self else { return }
            self.lock.lock()
            // 忽略已被替换/取消的旧定时器回调，避免修改间隔时多出一次点击
            if self.running && self.generation == myGeneration {
                // 每次点击时读取当前光标位置：鼠标动到哪里，就点哪里
                let point = CGEvent(source: nil)?.location ?? .zero
                self.postClick(at: point, button: self.button)
            }
            self.lock.unlock()
        }
        self.timer = t
        self.running = true
        t.resume()
        lock.unlock()
    }

    func stop() {
        lock.lock()
        running = false
        let t = timer
        timer = nil
        lock.unlock()
        t?.cancel()
    }

    private func postClick(at point: CGPoint, button: ClickButton) {
        guard let down = CGEvent(mouseEventSource: source, mouseType: button.downType, mouseCursorPosition: point, mouseButton: button.cgButton),
              let up = CGEvent(mouseEventSource: source, mouseType: button.upType, mouseCursorPosition: point, mouseButton: button.cgButton) else { return }
        down.setIntegerValueField(.mouseEventClickState, value: 1)
        up.setIntegerValueField(.mouseEventClickState, value: 1)
        // 不在按下和抬起之间 sleep：事件带着刚才读取的光标坐标，等待期间用户移动鼠标会让
        // 旧的抬起事件把光标往回拉。连续投递按下/抬起即可形成一次点击，光标不会被拖住。
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }
}

// MARK: - 快捷键模型

struct HotKeySpec: Equatable {
    var keyCode: UInt32
    var modifiers: UInt32
    var display: String

    static let defaultSpec = HotKeySpec(keyCode: UInt32(kVK_F8), modifiers: 0, display: "F8")

    private static let functionKeyCodes: Set<Int> = [
        kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10,
        kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20
    ]

    /// 为避免影响正常打字：不带修饰键时只允许 F1–F20。
    var isValid: Bool { modifiers != 0 || HotKeySpec.functionKeyCodes.contains(Int(keyCode)) }
}

private let keyDisplayNames: [Int: String] = [
    kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5",
    kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10",
    kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15",
    kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    kVK_ANSI_A: "A", kVK_ANSI_B: "B", kVK_ANSI_C: "C", kVK_ANSI_D: "D", kVK_ANSI_E: "E",
    kVK_ANSI_F: "F", kVK_ANSI_G: "G", kVK_ANSI_H: "H", kVK_ANSI_I: "I", kVK_ANSI_J: "J",
    kVK_ANSI_K: "K", kVK_ANSI_L: "L", kVK_ANSI_M: "M", kVK_ANSI_N: "N", kVK_ANSI_O: "O",
    kVK_ANSI_P: "P", kVK_ANSI_Q: "Q", kVK_ANSI_R: "R", kVK_ANSI_S: "S", kVK_ANSI_T: "T",
    kVK_ANSI_U: "U", kVK_ANSI_V: "V", kVK_ANSI_W: "W", kVK_ANSI_X: "X", kVK_ANSI_Y: "Y",
    kVK_ANSI_Z: "Z",
    kVK_ANSI_0: "0", kVK_ANSI_1: "1", kVK_ANSI_2: "2", kVK_ANSI_3: "3", kVK_ANSI_4: "4",
    kVK_ANSI_5: "5", kVK_ANSI_6: "6", kVK_ANSI_7: "7", kVK_ANSI_8: "8", kVK_ANSI_9: "9",
    kVK_ANSI_Minus: "-", kVK_ANSI_Equal: "=", kVK_ANSI_LeftBracket: "[", kVK_ANSI_RightBracket: "]",
    kVK_ANSI_Backslash: "\\", kVK_ANSI_Semicolon: ";", kVK_ANSI_Quote: "'", kVK_ANSI_Comma: ",",
    kVK_ANSI_Period: ".", kVK_ANSI_Slash: "/", kVK_ANSI_Grave: "`",
    kVK_Space: "空格", kVK_Return: "回车", kVK_Tab: "Tab", kVK_Escape: "Esc",
    kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Home: "↖", kVK_End: "↘",
    kVK_PageUp: "⇞", kVK_PageDown: "⇟", kVK_LeftArrow: "←", kVK_RightArrow: "→",
    kVK_UpArrow: "↑", kVK_DownArrow: "↓"
]

func keyDisplayName(for keyCode: UInt32) -> String {
    return keyDisplayNames[Int(keyCode)] ?? "键\(keyCode)"
}

func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
    var mods: UInt32 = 0
    if flags.contains(.control) { mods |= UInt32(controlKey) }
    if flags.contains(.option) { mods |= UInt32(optionKey) }
    if flags.contains(.shift) { mods |= UInt32(shiftKey) }
    if flags.contains(.command) { mods |= UInt32(cmdKey) }
    return mods
}

func modifierDisplay(_ modifiers: UInt32) -> String {
    var text = ""
    if modifiers & UInt32(controlKey) != 0 { text += "⌃" }
    if modifiers & UInt32(optionKey) != 0 { text += "⌥" }
    if modifiers & UInt32(shiftKey) != 0 { text += "⇧" }
    if modifiers & UInt32(cmdKey) != 0 { text += "⌘" }
    return text
}

func makeHotKeySpec(keyCode: UInt32, modifiers: UInt32) -> HotKeySpec {
    return HotKeySpec(keyCode: keyCode, modifiers: modifiers, display: modifierDisplay(modifiers) + keyDisplayName(for: keyCode))
}

// MARK: - 全局快捷键（Carbon）

final class GlobalHotKey {
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    var onPressed: (() -> Void)?

    @discardableResult
    func install(keyCode: UInt32, modifiers: UInt32) -> Bool {
        uninstall()
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { (_, _, userData) -> OSStatus in
                guard let userData = userData else { return OSStatus(eventNotHandledErr) }
                let hotKey = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
                DispatchQueue.main.async { hotKey.onPressed?() }
                return noErr
            },
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &handlerRef
        )
        guard installStatus == noErr else { return false }
        let hotKeyID = EventHotKeyID(signature: OSType(0x41434C4B), id: 1)
        let registerStatus = RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
        if registerStatus != noErr {
            if let ref = hotKeyRef {
                UnregisterEventHotKey(ref)
                hotKeyRef = nil
            }
            if let handler = handlerRef {
                RemoveEventHandler(handler)
                handlerRef = nil
            }
            return false
        }
        return true
    }

    func uninstall() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        if let handler = handlerRef {
            RemoveEventHandler(handler)
            handlerRef = nil
        }
    }

    deinit { uninstall() }
}

// MARK: - 快捷键录制窗口

final class HotKeyRecorder: NSObject {
    private var window: NSWindow?
    private var monitor: Any?
    private var pending: HotKeySpec = .defaultSpec
    private var savedSpec: HotKeySpec?
    private var nameLabel: NSTextField?
    private var hintLabel: NSTextField?

    func run(current: HotKeySpec) -> HotKeySpec? {
        pending = current
        savedSpec = nil
        buildWindow()
        guard let w = window else { return nil }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            self?.handleKeyDown(event)
            return nil
        }
        NSApp.activate(ignoringOtherApps: true)
        w.center()
        w.makeKeyAndOrderFront(nil)
        _ = NSApp.runModal(for: w)
        if let m = monitor {
            NSEvent.removeMonitor(m)
            monitor = nil
        }
        w.orderOut(nil)
        window = nil
        return savedSpec
    }

    private func buildWindow() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 256),
                         styleMask: [.titled], backing: .buffered, defer: false)
        w.title = "设置连点快捷键"
        w.isReleasedWhenClosed = false
        w.backgroundColor = .windowBackgroundColor
        guard let content = w.contentView else { return }

        let heading = NSTextField(labelWithString: "设置连点快捷键")
        heading.font = .systemFont(ofSize: 16, weight: .semibold)
        heading.alignment = .center
        heading.frame = NSRect(x: 20, y: 216, width: 460, height: 22)
        content.addSubview(heading)

        let instruction = NSTextField(wrappingLabelWithString: "直接按下新的快捷键即可录制，例如 F8、F9、⌃⌥S、⇧⌘K。\n单独字母/数字需配合 ⌘、⌃、⌥ 或 ⇧；F1–F20 可直接使用。")
        instruction.font = .systemFont(ofSize: 12)
        instruction.textColor = .secondaryLabelColor
        instruction.alignment = .center
        instruction.frame = NSRect(x: 24, y: 150, width: 452, height: 58)
        content.addSubview(instruction)

        let caption = NSTextField(labelWithString: "新快捷键")
        caption.font = .systemFont(ofSize: 12)
        caption.textColor = .secondaryLabelColor
        caption.alignment = .center
        caption.frame = NSRect(x: 20, y: 126, width: 460, height: 16)
        content.addSubview(caption)

        let name = NSTextField(labelWithString: pending.display)
        name.font = .systemFont(ofSize: 30, weight: .bold)
        name.alignment = .center
        name.frame = NSRect(x: 20, y: 84, width: 460, height: 40)
        content.addSubview(name)
        nameLabel = name

        let hint = NSTextField(wrappingLabelWithString: "正在等待按键…")
        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .secondaryLabelColor
        hint.alignment = .center
        hint.frame = NSRect(x: 20, y: 48, width: 460, height: 32)
        content.addSubview(hint)
        hintLabel = hint

        let reset = NSButton(title: "恢复默认（F8）", target: self, action: #selector(resetPressed))
        reset.bezelStyle = .rounded
        reset.frame = NSRect(x: 24, y: 12, width: 142, height: 30)
        content.addSubview(reset)

        let cancel = NSButton(title: "取消", target: self, action: #selector(cancelPressed))
        cancel.bezelStyle = .rounded
        cancel.frame = NSRect(x: 326, y: 12, width: 70, height: 30)
        content.addSubview(cancel)

        let save = NSButton(title: "保存", target: self, action: #selector(savePressed))
        save.bezelStyle = .rounded
        save.frame = NSRect(x: 402, y: 12, width: 70, height: 30)
        content.addSubview(save)

        window = w
    }

    private func handleKeyDown(_ event: NSEvent) {
        if event.isARepeat { return }
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        // 裸 Esc 用于取消录制（Esc 本身不能作为裸快捷键，避免影响正常操作）
        if event.keyCode == kVK_Escape && flags.isEmpty {
            cancelPressed()
            return
        }
        let spec = makeHotKeySpec(keyCode: UInt32(event.keyCode), modifiers: carbonModifiers(from: flags))
        guard spec.isValid else {
            hintLabel?.textColor = .systemRed
            hintLabel?.stringValue = "这个键单独使用会影响正常打字：请配合 ⌘、⌃、⌥ 或 ⇧，或改用 F1–F20。"
            NSSound.beep()
            return
        }
        pending = spec
        nameLabel?.stringValue = spec.display
        hintLabel?.textColor = .secondaryLabelColor
        hintLabel?.stringValue = "继续按键可重新录制；点“保存”生效，点“取消”放弃。"
    }

    @objc private func resetPressed() {
        pending = .defaultSpec
        nameLabel?.stringValue = pending.display
        hintLabel?.textColor = .secondaryLabelColor
        hintLabel?.stringValue = "已恢复默认 F8；点“保存”生效，点“取消”放弃。"
    }

    @objc private func savePressed() {
        savedSpec = pending
        NSApp.stopModal(withCode: .OK)
    }

    @objc private func cancelPressed() {
        savedSpec = nil
        NSApp.stopModal(withCode: .cancel)
    }
}

// MARK: - 菜单栏应用

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private enum State {
        case off        // 总开关关闭
        case enabledIdle // 总开关开启，连点已停止，等待快捷键
        case clicking   // 连点中
    }

    private let engine = ClickEngine()
    private let hotKey = GlobalHotKey()
    private var statusItem: NSStatusItem!
    private var state: State = .off
    private var clickButton: ClickButton = .left
    private var activity: NSObjectProtocol?
    private let intervalKey = "clickInterval"
    private let buttonKey = "clickButton"
    private let hotKeyCodeKey = "hotKeyKeyCode"
    private let hotKeyModsKey = "hotKeyModifiers"
    private let welcomeKey = "didShowWelcomeV2"

    private let intervals: [(title: String, value: TimeInterval)] = [
        ("每秒 100 次（间隔 0.01 秒）", 0.01),
        ("每秒 50 次（间隔 0.02 秒）", 0.02),
        ("每秒 20 次（间隔 0.05 秒）", 0.05),
        ("每秒 10 次（间隔 0.1 秒）", 0.1),
        ("每秒 4 次（间隔 0.25 秒）", 0.25),
        ("每秒 2 次（间隔 0.5 秒）", 0.5),
        ("每秒 1 次（间隔 1 秒）", 1.0),
    ]

    private var interval: TimeInterval {
        get {
            let v = UserDefaults.standard.double(forKey: intervalKey)
            return v > 0 ? v : 0.1
        }
        set { UserDefaults.standard.set(newValue, forKey: intervalKey) }
    }

    private var currentHotKey: HotKeySpec {
        get {
            let defaults = UserDefaults.standard
            guard defaults.object(forKey: hotKeyCodeKey) != nil else { return .defaultSpec }
            let code = UInt32(truncatingIfNeeded: defaults.integer(forKey: hotKeyCodeKey))
            let mods = UInt32(truncatingIfNeeded: defaults.integer(forKey: hotKeyModsKey))
            let spec = makeHotKeySpec(keyCode: code, modifiers: mods)
            return spec.isValid ? spec : .defaultSpec
        }
        set {
            let defaults = UserDefaults.standard
            defaults.set(Int(newValue.keyCode), forKey: hotKeyCodeKey)
            defaults.set(Int(newValue.modifiers), forKey: hotKeyModsKey)
        }
    }

    // MARK: 生命周期

    func applicationDidFinishLaunching(_ notification: Notification) {
        clickButton = UserDefaults.standard.integer(forKey: buttonKey) == 1 ? .right : .left
        setupStatusItem()

        hotKey.onPressed = { [weak self] in
            self?.handleHotKeyPressed()
        }

        refreshStatusItem()

        if !UserDefaults.standard.bool(forKey: welcomeKey) {
            UserDefaults.standard.set(true, forKey: welcomeKey)
            DispatchQueue.main.async { [weak self] in
                self?.showWelcome()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        engine.stop()
        if let token = activity {
            ProcessInfo.processInfo.endActivity(token)
            activity = nil
        }
        hotKey.uninstall()
    }

    // MARK: 状态栏

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "cursorarrow.click", accessibilityDescription: "鼠标连点器")
            button.image?.isTemplate = true
            button.imagePosition = .imageLeading
        }
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
    }

    private func refreshStatusItem() {
        guard let button = statusItem.button else { return }
        switch state {
        case .off:
            button.title = " 连点：关"
            button.image = NSImage(systemSymbolName: "cursorarrow", accessibilityDescription: "连点器已关闭")
            button.toolTip = "鼠标连点器：已关闭（总开关关）"
        case .enabledIdle:
            button.title = " 连点：待命"
            button.image = NSImage(systemSymbolName: "cursorarrow.click", accessibilityDescription: "连点器已开启，等待快捷键")
            button.toolTip = "鼠标连点器：已开启，按 \(currentHotKey.display) 开始/停止连点"
        case .clicking:
            button.title = " 连点：中"
            button.image = NSImage(systemSymbolName: "stop.circle.fill", accessibilityDescription: "正在连点")
            button.toolTip = "鼠标连点器：连点中，按 \(currentHotKey.display) 停止"
        }
        // 状态栏一律使用系统默认前景色，自动适配浅色/深色与透明菜单栏，避免彩色文字对比度不足看不清。
        // 状态差异由文案和图标形状表达：关闭=箭头，待命=点击箭头，连点中=停止图标。
        button.contentTintColor = nil
        button.image?.isTemplate = true
    }

    // MARK: 菜单

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let key = currentHotKey.display

        let statusText: String
        switch state {
        case .off:
            statusText = "状态：已关闭（先开启总开关，再按 \(key) 开始/停止连点）"
        case .enabledIdle:
            statusText = "状态：已开启，连点已停止（按 \(key) 开始）"
        case .clicking:
            statusText = "状态：连点中（\(clickButton.title)，每秒 \(rate(interval)) 次，按 \(key) 停止）"
        }
        let status = NSMenuItem(title: statusText, action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        menu.addItem(.separator())

        let master = NSMenuItem(title: "开启功能（总开关）", action: #selector(toggleMasterFromMenu), keyEquivalent: "")
        master.target = self
        master.state = state == .off ? .off : .on
        menu.addItem(master)

        let toggleTitle: String
        if state == .off {
            toggleTitle = "开始/停止连点（\(key)，需先开启总开关）"
        } else if state == .clicking {
            toggleTitle = "停止连点（\(key)）"
        } else {
            toggleTitle = "开始连点（\(key)）"
        }
        let toggle = NSMenuItem(title: toggleTitle, action: #selector(toggleClickingFromMenu), keyEquivalent: "")
        toggle.target = self
        toggle.isEnabled = state != .off
        menu.addItem(toggle)

        menu.addItem(.separator())

        let intervalItem = NSMenuItem(title: "点击间隔：每秒 \(rate(interval)) 次", action: nil, keyEquivalent: "")
        let intervalMenu = NSMenu()
        intervalMenu.autoenablesItems = false
        for option in intervals {
            let item = NSMenuItem(title: option.title, action: #selector(selectInterval(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = NSNumber(value: option.value)
            item.state = abs(option.value - interval) < 0.0001 ? .on : .off
            intervalMenu.addItem(item)
        }
        intervalItem.submenu = intervalMenu
        menu.addItem(intervalItem)

        let buttonItem = NSMenuItem(title: "连点按键：\(clickButton.title)", action: nil, keyEquivalent: "")
        let buttonMenu = NSMenu()
        buttonMenu.autoenablesItems = false
        for option in [ClickButton.left, ClickButton.right] {
            let item = NSMenuItem(title: option.title, action: #selector(selectClickButton(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = NSNumber(value: option == .right ? 1 : 0)
            item.state = clickButton == option ? .on : .off
            buttonMenu.addItem(item)
        }
        buttonItem.submenu = buttonMenu
        menu.addItem(buttonItem)

        let hotKeyItem = NSMenuItem(title: "设置连点快捷键…（当前：\(key)）", action: #selector(openHotKeyRecorder), keyEquivalent: "")
        hotKeyItem.target = self
        menu.addItem(hotKeyItem)

        let permission = NSMenuItem(title: "打开“\(permissionName)”设置…", action: #selector(openAccessibilitySettings), keyEquivalent: "")
        permission.target = self
        menu.addItem(permission)

        let help = NSMenuItem(title: "使用说明", action: #selector(showHelp), keyEquivalent: "")
        help.target = self
        menu.addItem(help)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "退出连点器", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    private func rate(_ value: TimeInterval) -> Int {
        return max(1, Int((1.0 / value).rounded()))
    }

    /// macOS 27 起，原“辅助功能”授权改名为“系统与App保护覆盖”，设置面板叫“隐私与安全”。
    private var permissionName: String {
        if #available(macOS 27.0, *) { return "系统与App保护覆盖" }
        return "辅助功能"
    }

    // MARK: 操作

    @objc private func toggleMasterFromMenu() {
        if state == .off {
            enableMaster()
        } else {
            disableMaster()
        }
    }

    @objc private func toggleClickingFromMenu() {
        guard state != .off else { return }
        if state == .clicking {
            stopClicking()
        } else {
            startClicking()
        }
    }

    @objc private func selectInterval(_ sender: NSMenuItem) {
        guard let number = sender.representedObject as? NSNumber else { return }
        let newValue = number.doubleValue
        interval = newValue
        if state == .clicking {
            engine.start(button: clickButton, interval: newValue)
        }
    }

    @objc private func selectClickButton(_ sender: NSMenuItem) {
        guard let number = sender.representedObject as? NSNumber else { return }
        let newButton: ClickButton = number.intValue == 1 ? .right : .left
        clickButton = newButton
        UserDefaults.standard.set(newButton == .right ? 1 : 0, forKey: buttonKey)
        if state == .clicking {
            engine.start(button: newButton, interval: interval)
        }
    }

    @objc private func openHotKeyRecorder() {
        if state == .clicking { stopClicking() }
        let wasMasterOn = state != .off
        let originalSpec = currentHotKey
        hotKey.uninstall()

        // 等菜单收起后再弹出录制窗口
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            let recorder = HotKeyRecorder()
            let picked = recorder.run(current: originalSpec)
            let oldSpec = originalSpec
            if let picked = picked, picked != oldSpec {
                if wasMasterOn {
                    if self.install(spec: picked) {
                        self.currentHotKey = picked
                    } else {
                        self.currentHotKey = oldSpec
                        if self.install(spec: oldSpec) {
                            self.showAlert(title: "快捷键无法注册",
                                           text: "“\(picked.display)”可能已被系统或其他 App 占用，已保留原来的“\(oldSpec.display)”。请换一个组合。")
                        } else {
                            self.hotKey.uninstall()
                            self.state = .off
                            self.showAlert(title: "快捷键无法注册",
                                           text: "“\(picked.display)”和原来的“\(oldSpec.display)”都无法注册，总开关已关闭。请重新设置一个可用的快捷键后再开启功能。")
                        }
                    }
                } else {
                    self.currentHotKey = picked
                }
            } else if wasMasterOn {
                // 取消或快捷键没变：恢复原来的快捷键
                if !self.install(spec: oldSpec) {
                    self.hotKey.uninstall()
                    self.state = .off
                    self.showAlert(title: "快捷键无法注册",
                                   text: "原来的快捷键“\(oldSpec.display)”无法注册，总开关已关闭。请重新设置一个可用的快捷键后再开启功能。")
                }
            }
            self.refreshStatusItem()
        }
    }

    @objc private func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func showHelp() {
        DispatchQueue.main.async { [weak self] in
            self?.presentHelpAlert()
        }
    }

    @objc private func quit() {
        disableMaster()
        NSApp.terminate(nil)
    }

    // MARK: 连点状态机

    @discardableResult
    private func install(spec: HotKeySpec) -> Bool {
        hotKey.uninstall()
        return hotKey.install(keyCode: spec.keyCode, modifiers: spec.modifiers)
    }

    private func handleHotKeyPressed() {
        guard state != .off else { return }
        if state == .clicking {
            stopClicking()
        } else {
            startClicking()
        }
    }

    /// 打开总开关：申请/检查权限，注册当前快捷键，进入待命状态。
    private func enableMaster() {
        guard state == .off else { return }
        guard ensureAccessibility() else { return }
        guard install(spec: currentHotKey) else {
            showAlert(title: "快捷键 \(currentHotKey.display) 无法注册",
                       text: "这个快捷键可能已被系统或其他 App 占用。\n\n请在菜单里点“设置连点快捷键…”换一个组合，然后再开启功能。")
            return
        }
        state = .enabledIdle
        refreshStatusItem()
    }

    /// 关闭总开关：停止连点并注销快捷键，快捷键不再生效。
    private func disableMaster() {
        stopClicking()
        hotKey.uninstall()
        if state != .off {
            state = .off
            refreshStatusItem()
        }
    }

    private func startClicking() {
        guard state == .enabledIdle else { return }
        state = .clicking
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "正在自动连点")
        engine.start(button: clickButton, interval: interval)
        refreshStatusItem()
    }

    /// 仅停止连点，总开关保持开启。
    private func stopClicking() {
        engine.stop()
        if let token = activity {
            ProcessInfo.processInfo.endActivity(token)
            activity = nil
        }
        if state == .clicking {
            state = .enabledIdle
            refreshStatusItem()
        }
    }

    // MARK: 权限与提示

    private func ensureAccessibility() -> Bool {
        if AXIsProcessTrusted() { return true }
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([promptKey: true] as CFDictionary)
        showAccessibilityAlert()
        return false
    }

    private func showAlert(title: String, text: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.alertStyle = .warning
        alert.addButton(withTitle: "知道了")
        alert.runModal()
    }

    private func showAccessibilityAlert() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "需要开启“\(permissionName)”权限"
        if #available(macOS 27.0, *) {
            alert.informativeText = "连点器需要“系统与App保护覆盖”权限，才能自动发送点击事件。\n\nmacOS 27 起，原来的“辅助功能”权限已改名为“系统与App保护覆盖”。请到 系统设置 → 隐私与安全 → 系统与App保护覆盖，点“覆盖系统保护”添加“鼠标连点器”并允许（如果有“最近请求”，可直接选它）；询问控制范围时选“控制整台 Mac 和所有 App”。\n\n授权后回到菜单栏，再点一次“开启功能”。如果仍不生效，请退出并重新打开本应用。"
        } else {
            alert.informativeText = "连点器需要“辅助功能”权限，才能自动发送点击事件。\n\n请到 系统设置 → 隐私与安全性 → 辅助功能，找到并勾选“鼠标连点器”。授权后回到菜单栏，再点一次“开启功能”。\n\n如果勾选后仍不生效，请退出并重新打开本应用。"
        }
        alert.alertStyle = .informational
        alert.addButton(withTitle: "打开系统设置")
        alert.addButton(withTitle: "稍后")
        if alert.runModal() == .alertFirstButtonReturn {
            openAccessibilitySettings()
        }
    }

    // MARK: 首次启动引导

    private func showWelcome() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "鼠标连点器已启动"
        alert.informativeText = "它会常驻在屏幕顶部菜单栏，显示为“连点：关”。\n\n使用步骤：\n1. 点“开启功能（总开关）”，菜单栏会变成“连点：待命”\n2. 把鼠标移到想点击的位置，按 \(currentHotKey.display) 开始/停止连点；连点期间鼠标可以自由移动，点哪里就点哪里\n3. 快捷键可在菜单里点“设置连点快捷键…”自行修改\n\n首次使用需要授予“\(permissionName)”权限。"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "开启功能")
        alert.addButton(withTitle: "稍后")
        if alert.runModal() == .alertFirstButtonReturn {
            enableMaster()
        }
    }

    private func presentHelpAlert() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "使用说明"
        let permissionStep: String
        if #available(macOS 27.0, *) {
            permissionStep = "7. 第一次使用需在 系统设置 → 隐私与安全 → 系统与App保护覆盖 中点“覆盖系统保护”添加并允许本应用（选“控制整台 Mac 和所有 App”）。"
        } else {
            permissionStep = "7. 第一次使用需在 系统设置 → 隐私与安全性 → 辅助功能 中勾选本应用。"
        }
        alert.informativeText = "1. 在菜单栏点“连点：关”，选择“开启功能（总开关）”。\n2. 把鼠标移到想点击的位置，按 \(currentHotKey.display) 开始连点；再按一次即可停止连点，总开关保持开启。\n3. 连点期间鼠标可以自由移动，点击会跟随鼠标当前位置；需要先停下时按 \(currentHotKey.display)。\n4. 菜单里的“连点按键”可选择左键或右键；“点击间隔”可选每秒 1～100 次。\n5. 在“设置连点快捷键…”里可以录入新快捷键（例如 F9、⌃⌥S、⇧⌘K；单独的字母/数字需加修饰键，F1–F20 可直接用）。\n6. 关闭总开关后，快捷键不再生效。\n" + permissionStep
        alert.alertStyle = .informational
        alert.addButton(withTitle: "知道了")
        alert.runModal()
    }
}

// MARK: - 入口

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
