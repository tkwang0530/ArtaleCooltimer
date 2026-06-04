import Cocoa
import Carbon
import Combine

class KeyMonitor: ObservableObject {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var modifierFlags: CGEventFlags = []

    struct KeyEvent: Equatable {
        let key: String
        let timestamp: Date
    }
    
    @Published var lastKeyEvent: KeyEvent = KeyEvent(key: "", timestamp: Date())
    @Published var isMonitoring: Bool = false
    @Published var permissionError: Bool = false
    
    init() {}
    
    func startMonitoring() {
        stopMonitoring()

        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        let accessEnabled = AXIsProcessTrustedWithOptions(options)
        
        if !accessEnabled {
            updateState(isMonitoring: false, permissionError: true)
            return
        }
        
        let eventMask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
        
        guard let eventTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: CGEventMask(eventMask),
            callback: { (proxy, type, event, refcon) -> Unmanaged<CGEvent>? in
                let monitor = Unmanaged<KeyMonitor>.fromOpaque(refcon!).takeUnretainedValue()
                
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    if let tap = monitor.eventTap {
                        CGEvent.tapEnable(tap: tap, enable: true)
                    }
                    return nil
                }
                
                if type == .keyDown || type == .flagsChanged {
                    monitor.handleKeyEvent(event: event, type: type)
                }
                
                return Unmanaged.passUnretained(event)
            },
            userInfo: UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        ) else {
            updateState(isMonitoring: false, permissionError: true)
            return
        }
        
        self.eventTap = eventTap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: eventTap, enable: true)
        
        updateState(isMonitoring: true, permissionError: false)
    }

    private func handleKeyEvent(event: CGEvent, type: CGEventType) {
        let key: String?

        if type == .flagsChanged {
            key = newlyPressedModifier(from: event.flags)
        } else {
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            key = keyCodeToString(keyCode: Int(keyCode))
        }

        guard let key else { return }

        DispatchQueue.main.async {
            self.lastKeyEvent = KeyEvent(key: key, timestamp: Date())
        }
    }

    private func newlyPressedModifier(from flags: CGEventFlags) -> String? {
        defer { modifierFlags = flags }

        let modifiers: [(CGEventFlags, String)] = [
            (.maskControl, "Ctrl"),
            (.maskAlternate, "Alt"),
            (.maskShift, "Shift"),
            (.maskCommand, "Cmd")
        ]

        for (flag, name) in modifiers {
            if flags.contains(flag), !modifierFlags.contains(flag) {
                return name
            }
        }

        return nil
    }
    
    private func keyCodeToString(keyCode: Int) -> String? {
        let keyMap: [Int: String] = [
            0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G",
            12: "Q", 13: "W", 14: "E", 15: "R",
            6: "Z", 7: "X", 8: "C", 9: "V", 11: "B",
            34: "I", 31: "O", 35: "P",
            49: "Space",
            18: "1", 19: "2", 20: "3", 21: "4", 23: "5",
            22: "6", 26: "7", 28: "8", 25: "9", 29: "0",
            82: "Num0", 83: "Num1", 84: "Num2", 85: "Num3",
            86: "Num4", 87: "Num5", 88: "Num6",
            89: "Num7", 91: "Num8", 92: "Num9",
            53: "Esc", 48: "Tab",
            59: "Ctrl", 62: "Ctrl",
            58: "Alt", 61: "Alt",
            56: "Shift", 60: "Shift",
            55: "Cmd", 54: "Cmd",
            123: "←", 124: "→", 125: "↓", 126: "↑",
            122: "F1", 120: "F2", 99: "F3", 118: "F4",
            96: "F5", 97: "F6", 98: "F7", 100: "F8",
            101: "F9", 109: "F10", 103: "F11", 111: "F12",
            114: "Help", 115: "Home", 116: "PgUp", 117: "Del", 119: "End", 121: "PgDn"
        ]
        return keyMap[keyCode]
    }
    
    func stopMonitoring(updateState shouldUpdateState: Bool = true) {
        if let eventTap = eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
        }

        if let runLoopSource = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        }

        eventTap = nil
        runLoopSource = nil
        modifierFlags = []

        if shouldUpdateState {
            updateState(isMonitoring: false, permissionError: permissionError)
        }
    }

    private func updateState(isMonitoring: Bool, permissionError: Bool) {
        DispatchQueue.main.async {
            self.isMonitoring = isMonitoring
            self.permissionError = permissionError
        }
    }
    
    deinit {
        stopMonitoring(updateState: false)
    }
}
