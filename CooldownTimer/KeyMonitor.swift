import Cocoa
import Carbon
import Combine

class KeyMonitor: ObservableObject {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var healthTimer: Timer?
    private var modifierFlags: CGEventFlags = []

    struct KeyEvent: Equatable {
        let key: String
        let timestamp: Date
    }
    
    @Published var lastKeyEvent: KeyEvent = KeyEvent(key: "", timestamp: Date())
    @Published var isMonitoring: Bool = false
    @Published var permissionError: Bool = false
    
    init() {}
    
    func startMonitoring(automaticallyReconnect: Bool = false) {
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
            callback: { (_, type, event, refcon) -> Unmanaged<CGEvent>? in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let monitor = Unmanaged<KeyMonitor>.fromOpaque(refcon).takeUnretainedValue()
                
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    monitor.recoverDisabledTap()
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
        
        let enabled = CGEvent.tapIsEnabled(tap: eventTap)
        updateState(isMonitoring: enabled, permissionError: !enabled)
        if automaticallyReconnect {
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
                self?.recoverDisabledTap(automaticallyReconnect: true)
            }
            RunLoop.main.add(timer, forMode: .common)
            healthTimer = timer
        }
    }

    private func recoverDisabledTap(automaticallyReconnect: Bool = false) {
        guard let tap = eventTap else { return }

        if CFMachPortIsValid(tap) {
            if !CGEvent.tapIsEnabled(tap: tap) {
                modifierFlags = []
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            if CGEvent.tapIsEnabled(tap: tap) {
                if !isMonitoring || permissionError {
                    updateState(isMonitoring: true, permissionError: false)
                }
                return
            }
        }

        if automaticallyReconnect {
            startMonitoring(automaticallyReconnect: true)
        } else {
            updateState(isMonitoring: false, permissionError: false)
        }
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
    
    func keyCodeToString(keyCode: Int) -> String? {
        let keyMap: [Int: String] = [
            kVK_ANSI_Q: "Q", kVK_ANSI_W: "W", kVK_ANSI_E: "E", kVK_ANSI_R: "R",
            kVK_ANSI_T: "T", kVK_ANSI_Y: "Y", kVK_ANSI_U: "U", kVK_ANSI_I: "I",
            kVK_ANSI_O: "O", kVK_ANSI_P: "P",
            kVK_ANSI_A: "A", kVK_ANSI_S: "S", kVK_ANSI_D: "D", kVK_ANSI_F: "F",
            kVK_ANSI_G: "G", kVK_ANSI_H: "H", kVK_ANSI_J: "J", kVK_ANSI_K: "K",
            kVK_ANSI_L: "L",
            kVK_ANSI_Z: "Z", kVK_ANSI_X: "X", kVK_ANSI_C: "C", kVK_ANSI_V: "V",
            kVK_ANSI_B: "B", kVK_ANSI_N: "N", kVK_ANSI_M: "M",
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
        healthTimer?.invalidate()
        healthTimer = nil
        if let eventTap = eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
        }

        if let runLoopSource = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        }

        if let eventTap {
            CFMachPortInvalidate(eventTap)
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
