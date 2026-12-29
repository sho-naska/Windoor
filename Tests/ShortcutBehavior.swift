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
        // Quartz event fixtures are allocated, not posted. Check both remote and local
        // click event shapes: the event source cannot turn an unowned release into ours.
        let events: [(CGEventType, CGMouseButton, Int64, MouseButton?)] = [
            (.leftMouseUp, .left, 0, .left), (.rightMouseUp, .right, 1, .right),
            (.leftMouseUp, .left, 1, .left), (.rightMouseUp, .right, 0, .right),
            (.otherMouseUp, .center, 2, .center), (.otherMouseUp, .center, 3, nil),
            (.leftMouseDown, .left, 0, nil), (.rightMouseDown, .right, 1, nil),
            (.otherMouseDown, .center, 2, nil), (.rightMouseDragged, .right, 1, nil)
        ]
        var releaseCases = 0
        for sourceState: CGEventSourceStateID in [.privateState, .combinedSessionState, .hidSystemState] {
            let source = CGEventSource(stateID: sourceState)
            for (type, button, number, expectedOwner) in events {
                guard let event = CGEvent(mouseEventSource: source, mouseType: type,
                                          mouseCursorPosition: .zero, mouseButton: button) else {
                    preconditionFailure("Could not allocate mouse event")
                }
                if event.getIntegerValueField(.mouseEventButtonNumber) != number {
                    event.setIntegerValueField(.mouseEventButtonNumber, value: number)
                }
                let buttonNumber = event.getIntegerValueField(.mouseEventButtonNumber)
                for activeButton: MouseButton? in [nil, .left, .right, .center] {
                    let expected = activeButton != nil && activeButton == expectedOwner
                    precondition(MouseButton.ownsRelease(activeButton, eventType: event.type,
                        buttonNumber: buttonNumber) == expected,
                        "Wrong mouse ownership: source=\(sourceState) type=\(type) button=\(buttonNumber) owner=\(String(describing: activeButton))")
                    releaseCases += 1
                }
            }
        }
        print("PASS: \(releaseCases) mouse ownership cases across 3 Quartz event-source states")
        print("PASS: exact shortcut, dedicated axis during drag, F/JIS/unknown labels")
    }
}
