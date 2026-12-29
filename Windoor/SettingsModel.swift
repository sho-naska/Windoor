import Foundation
import Combine
import Cocoa
import Carbon

// マウスボタンの種類
enum MouseButton: String, Codable, CaseIterable, Identifiable {
    case left = "leftClick"   // 翻訳キー
    case right = "rightClick"
    case center = "centerClick"
    
    var id: String { self.rawValue }

    // Only the exact mouse-up belonging to a captured drag can be suppressed.
    // An absent owner means ordinary clicks must continue to their recipients.
    static func ownsRelease(_ activeButton: MouseButton?, eventType: CGEventType, buttonNumber: Int64) -> Bool {
        switch activeButton {
        case .left: return eventType == .leftMouseUp
        case .right: return eventType == .rightMouseUp
        case .center: return eventType == .otherMouseUp && buttonNumber == 2
        case nil: return false
        }
    }
    
    // 表示用テキストを動的に取得
    func localizedName(lang: AppLanguage) -> String {
        return LocalizationManager.shared.text(self.rawValue, language: lang)
    }
}

enum ResizeAnchorPoint: String, Codable, CaseIterable, Identifiable {
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight
    case nearestCorner
    case farthestCorner

    var id: String { rawValue }

    func localizedName(lang: AppLanguage) -> String {
        LocalizationManager.shared.text(rawValue, language: lang)
    }
}

// ショートカット設定
struct ShortcutSetting: Codable, Equatable {
    var keyCode: Int = -1
    var flags: UInt = 0
    var mouseButton: MouseButton
    var allowModifierOnly: Bool = true
    
    var keyDisplayString: String {
        var parts: [String] = []
        
        let eventFlags = NSEvent.ModifierFlags(rawValue: flags)
        if eventFlags.contains(.control) { parts.append("⌃") }
        if eventFlags.contains(.option) { parts.append("⌥") }
        if eventFlags.contains(.shift) { parts.append("⇧") }
        if eventFlags.contains(.command) { parts.append("⌘") }
        
        if keyCode >= 0, let char = key(keyCode) {
            parts.append(char)
        } else if keyCode == -1 && parts.isEmpty {
            return "None"
        }
        
        return parts.joined(separator: "")
    }
    
    private func key(_ code: Int) -> String? {
        let fixed = [36,48,49,51,53,102,104,123,124,125,126,122,120,99,118,96,97,98,100,101,109,103,111,105,107,113,106,64,79,80,90]
        if !fixed.contains(code), let label = translatedKey(code) { return label }
        switch code {
        case 29: return "0"; case 18: return "1"; case 19: return "2"; case 20: return "3"
        case 21: return "4"; case 23: return "5"; case 22: return "6"; case 26: return "7"
        case 28: return "8"; case 25: return "9"; case 0: return "A"; case 11: return "B"
        case 8: return "C"; case 2: return "D"; case 14: return "E"; case 3: return "F"
        case 5: return "G"; case 4: return "H"; case 34: return "I"; case 38: return "J"
        case 40: return "K"; case 37: return "L"; case 46: return "M"; case 45: return "N"
        case 31: return "O"; case 35: return "P"; case 12: return "Q"; case 15: return "R"
        case 1: return "S"; case 17: return "T"; case 32: return "U"; case 9: return "V"
        case 13: return "W"; case 7: return "X"; case 16: return "Y"; case 6: return "Z"
        case 49: return "Space"; case 36: return "Return"; case 48: return "Tab"
        case 51: return "Delete"; case 53: return "Esc"
        case 123: return "←"; case 124: return "→"; case 125: return "↓"; case 126: return "↑"
        case 122,120,99,118,96,97,98,100,101,109,103,111,105,107,113,106,64,79,80,90:
            let f = [122,120,99,118,96,97,98,100,101,109,103,111,105,107,113,106,64,79,80,90]
            return "F" + String(f.firstIndex(of: code)! + 1)
        case 102: return "英数"
        case 104: return "かな"
        default: return "Key " + String(code)
        }
    }
    
    private func translatedKey(_ code: Int) -> String? {
        guard (0...127).contains(code), code != 49,
              let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue()
        guard let bytes = CFDataGetBytePtr(data) else { return nil }
        let layout = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)
        var dead: UInt32 = 0, length = 0
        var chars = [UniChar](repeating: 0, count: 8)
        let status = UCKeyTranslate(layout, UInt16(code), UInt16(kUCKeyActionDisplay), 0,
            UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 8, &length, &chars)
        guard status == noErr, length > 0 else { return nil }
        let text = String(utf16CodeUnits: chars, count: length)
        guard !text.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) || (0xF700...0xF8FF).contains($0.value) }) else { return nil }
        return text.uppercased()
    }

    func matches(eventFlags: CGEventFlags, eventKeyCode: Int64?, allowingExtraModifiers: Bool = false) -> Bool {
        let targetFlags = NSEvent.ModifierFlags(rawValue: flags)
        let requiredMask: NSEvent.ModifierFlags = [.command, .shift, .control, .option]
        
        let relevantTarget = targetFlags.intersection(requiredMask)
        
        let actual = NSEvent.ModifierFlags(rawValue: UInt(eventFlags.rawValue)).intersection(requiredMask)
        let matchesFlags = allowingExtraModifiers ? actual.isSuperset(of: relevantTarget) : actual == relevantTarget

        if keyCode >= 0 {
            guard let code = eventKeyCode else { return false }
            return matchesFlags && (Int(code) == keyCode)
        } else {
            if relevantTarget.isEmpty { return false }
            return matchesFlags
        }
    }
    
    var isEmpty: Bool {
        return !hasKeyboardTrigger
    }

    var hasKeyboardTrigger: Bool {
        if keyCode >= 0 { return true }
        let modifierMask: NSEvent.ModifierFlags = [.command, .shift, .control, .option]
        return !NSEvent.ModifierFlags(rawValue: flags).intersection(modifierMask).isEmpty
    }

    var isLeftClickOnly: Bool {
        mouseButton == .left && !hasKeyboardTrigger
    }

    func isHeld(eventFlags: CGEventFlags, pressedKeyCodes: Set<Int>) -> Bool {
        guard !isEmpty else { return false }
        if keyCode >= 0 {
            let isKeyPressed = pressedKeyCodes.contains(keyCode) ||
                CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(keyCode))
            guard isKeyPressed else { return false }
            return matches(eventFlags: eventFlags, eventKeyCode: Int64(keyCode), allowingExtraModifiers: true)
        }
        return matches(eventFlags: eventFlags, eventKeyCode: nil, allowingExtraModifiers: true)
    }
}

/// A repeat or release belongs to the recipient of the original, non-repeat down.
struct ShortcutKeyOwnership {
    private var captured = Set<Int>()
    mutating func capture(_ code: Int) { captured.insert(code) }
    func ownsRepeat(_ code: Int) -> Bool { captured.contains(code) }
    mutating func release(_ code: Int) -> Bool { captured.remove(code) != nil }
    mutating func reset() { captured.removeAll() }
}

/// An in-progress edit owns a value copy; cancellation never needs to undo persisted settings.
struct ShortcutRecordingDraft {
    var value: ShortcutSetting
    init(_ saved: ShortcutSetting) {
        value = saved
        value.keyCode = -1
        value.flags = 0
    }
}

// 言語変更通知用の名前
extension Notification.Name {
    static let windoorCancelRecording = Notification.Name("windoorCancelRecording")
    static let languageDidChange = Notification.Name("languageDidChange")
    static let menuBarIconVisibilityDidChange = Notification.Name("menuBarIconVisibilityDidChange")
}

class SettingsModel: ObservableObject {
    @Published var isMoveEnabled: Bool {
        didSet {
            if isMoveEnabled && !moveSetting.hasKeyboardTrigger {
                isMoveEnabled = false
            }
            save(isMoveEnabled, key: "isMoveEnabled")
        }
    }
    
    @Published var isResizeEnabled: Bool {
        didSet {
            if isResizeEnabled && !resizeSetting.hasKeyboardTrigger {
                isResizeEnabled = false
            }
            save(isResizeEnabled, key: "isResizeEnabled")
        }
    }
    
    @Published var isRecording: Bool = false
    
    @Published var recordingTimeout: Double {
        didSet { save(recordingTimeout, key: "recordingTimeout") }
    }

    @Published var preserveWindowOrder: Bool {
        didSet { save(preserveWindowOrder, key: "preserveWindowOrder") }
    }

    @Published var horizontalConstraintSetting: ShortcutSetting {
        didSet { save(horizontalConstraintSetting, key: "horizontalConstraintSetting") }
    }

    @Published var verticalConstraintSetting: ShortcutSetting {
        didSet { save(verticalConstraintSetting, key: "verticalConstraintSetting") }
    }

    @Published var resizeAnchorPoint: ResizeAnchorPoint {
        didSet { save(resizeAnchorPoint, key: "resizeAnchorPoint") }
    }
    
    @Published var language: AppLanguage {
        didSet {
            save(language, key: "language")
            // 言語が変更されたら通知を送る（メニューバー更新用）
            NotificationCenter.default.post(name: .languageDidChange, object: nil)
        }
    }
    
    @Published var moveSetting: ShortcutSetting {
        didSet {
            save(moveSetting, key: "moveSetting")
            if !moveSetting.hasKeyboardTrigger {
                isMoveEnabled = false
            } else if !oldValue.hasKeyboardTrigger {
                isMoveEnabled = true
            }
        }
    }
    
    @Published var resizeSetting: ShortcutSetting {
        didSet {
            save(resizeSetting, key: "resizeSetting")
            if !resizeSetting.hasKeyboardTrigger {
                isResizeEnabled = false
            } else if !oldValue.hasKeyboardTrigger {
                isResizeEnabled = true
            }
        }
    }

    @Published var showMenuBarIcon: Bool {
        didSet {
            save(showMenuBarIcon, key: "showMenuBarIcon")
            NotificationCenter.default.post(name: .menuBarIconVisibilityDidChange, object: nil)
        }
    }
    
    // 追加: ログイン時に自動実行
    @Published var launchAtLogin: Bool {
        didSet {
            LoginItemManager.shared.setLaunchAtLogin(launchAtLogin)
            launchAtLogin = LoginItemManager.shared.isLaunchAtLoginEnabled()
            save(launchAtLogin, key: "launchAtLogin")
        }
    }
    
    var hasConflict: Bool {
        if moveSetting.isEmpty || resizeSetting.isEmpty { return false }
        
        if isMoveEnabled && isResizeEnabled {
            return moveSetting.keyCode == resizeSetting.keyCode &&
                   moveSetting.flags == resizeSetting.flags &&
                   moveSetting.mouseButton == resizeSetting.mouseButton
        }
        return false
    }
    
    init() {
        let defaultMove = ShortcutSetting(
            keyCode: -1,
            flags: NSEvent.ModifierFlags.control.rawValue | NSEvent.ModifierFlags.command.rawValue,
            mouseButton: .left,
            allowModifierOnly: true
        )
        let defaultResize = ShortcutSetting(
            keyCode: -1,
            flags: NSEvent.ModifierFlags.shift.rawValue | NSEvent.ModifierFlags.command.rawValue,
            mouseButton: .left,
            allowModifierOnly: true
        )
        let loadedMove = SettingsModel.load(key: "moveSetting", type: ShortcutSetting.self) ?? defaultMove
        let loadedResize = SettingsModel.load(key: "resizeSetting", type: ShortcutSetting.self) ?? defaultResize
        let storedMoveEnabled = SettingsModel.loadBool(key: "isMoveEnabled") ?? true
        let storedResizeEnabled = SettingsModel.loadBool(key: "isResizeEnabled") ?? true

        self.isMoveEnabled = storedMoveEnabled && loadedMove.hasKeyboardTrigger
        self.isResizeEnabled = storedResizeEnabled && loadedResize.hasKeyboardTrigger
        self.recordingTimeout = SettingsModel.loadDouble(key: "recordingTimeout") ?? 1.5
        self.preserveWindowOrder = SettingsModel.loadBool(key: "preserveWindowOrder") ?? false

        let defaultAxisConstraint = ShortcutSetting(
            keyCode: -1,
            flags: NSEvent.ModifierFlags.shift.rawValue,
            mouseButton: .left,
            allowModifierOnly: true
        )
        self.horizontalConstraintSetting = SettingsModel.load(
            key: "horizontalConstraintSetting",
            type: ShortcutSetting.self
        ) ?? defaultAxisConstraint
        self.verticalConstraintSetting = SettingsModel.load(
            key: "verticalConstraintSetting",
            type: ShortcutSetting.self
        ) ?? defaultAxisConstraint
        self.resizeAnchorPoint = SettingsModel.load(
            key: "resizeAnchorPoint",
            type: ResizeAnchorPoint.self
        ) ?? .topLeft
        
        if let langData = UserDefaults.standard.data(forKey: "language"),
           let lang = try? JSONDecoder().decode(AppLanguage.self, from: langData) {
            self.language = lang
        } else {
            self.language = .system
        }
        
        self.moveSetting = loadedMove
        self.resizeSetting = loadedResize
        self.showMenuBarIcon = SettingsModel.loadBool(key: "showMenuBarIcon") ?? true
        
        self.launchAtLogin = LoginItemManager.shared.isLaunchAtLoginEnabled()
    }
    
    private func save<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
    
    private static func load<T: Decodable>(key: String, type: T.Type) -> T? {
        if let data = UserDefaults.standard.data(forKey: key),
           let value = try? JSONDecoder().decode(type, from: data) {
            return value
        }
        return nil
    }

    private static func loadBool(key: String) -> Bool? {
        load(key: key, type: Bool.self) ?? (UserDefaults.standard.object(forKey: key) as? Bool)
    }

    private static func loadDouble(key: String) -> Double? {
        load(key: key, type: Double.self) ?? (UserDefaults.standard.object(forKey: key) as? Double)
    }
}
