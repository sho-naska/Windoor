import AppKit
// Standalone regression test: does not open any windows, install taps or change preferences.
@main enum ShortcutBehavior {
    static func main() {
        var ownership = ShortcutKeyOwnership()
        precondition(!ownership.ownsRepeat(15) && !ownership.release(15))
        ownership.capture(15)
        precondition(ownership.ownsRepeat(15) && ownership.release(15) && !ownership.release(15))
        ownership.capture(18)
        ownership.reset()
        precondition(!ownership.ownsRepeat(18))
        let cc = NSEvent.ModifierFlags([.control, .command]).rawValue
        let shortcut = ShortcutSetting(keyCode: 40, flags: cc, mouseButton: .center)
        precondition(shortcut.matches(eventFlags: [.maskControl, .maskCommand], eventKeyCode: 40))
        precondition(!shortcut.matches(eventFlags: [.maskControl, .maskCommand, .maskShift], eventKeyCode: 40))
        precondition(!shortcut.matches(eventFlags: .maskControl, eventKeyCode: 40))
        precondition(!shortcut.matches(eventFlags: [.maskControl, .maskCommand], eventKeyCode: 41))
        var draft: ShortcutRecordingDraft? = ShortcutRecordingDraft(shortcut)
        precondition(draft?.value.keyCode == -1 && draft?.value.flags == 0)
        draft?.value.flags = 5
        draft = nil
        precondition(shortcut.flags == cc && shortcut.keyCode == 40 && shortcut.mouseButton == .center)
        let axis = ShortcutSetting(keyCode: -1, flags: NSEvent.ModifierFlags.shift.rawValue, mouseButton: .left)
        precondition(axis.isHeld(eventFlags: [.maskShift, .maskControl, .maskCommand], pressedKeyCodes: []))
        for (code, label) in [(122,"F1"), (111,"F12"), (102,"英数"), (104,"かな"), (999,"Key 999")] {
            let item = ShortcutSetting(keyCode: code, flags: 0, mouseButton: .right)
            precondition(item.keyDisplayString == label, "key: " + String(code) + " was " + item.keyDisplayString)
        }
        print("PASS: exact shortcut, dedicated axis during drag, F/JIS/unknown labels")
    }
}
