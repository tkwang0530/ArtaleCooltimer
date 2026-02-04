import Cocoa
import Carbon
import Combine

class KeyMonitor: ObservableObject {
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    struct KeyEvent: Equatable {
        let key: String
        let timestamp: Date
    }
    
    @Published var lastKeyEvent: KeyEvent = KeyEvent(key: "", timestamp: Date())
    @Published var isMonitoring: Bool = false
    @Published var permissionError: Bool = false
    
    init() {
        print("KeyMonitor initialized")
    }
    
    func startMonitoring() {
        print("Starting monitoring... [PID: \(ProcessInfo.processInfo.processIdentifier)]")

        let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeRetainedValue() as String: true]
        let accessEnabled = AXIsProcessTrustedWithOptions(options)
        
        print("Accessibility Enabled: \(accessEnabled)")
        
        if !accessEnabled {
            print("需要輔助功能權限")
            DispatchQueue.main.async {
                self.permissionError = true
                self.isMonitoring = false
            }
            return
        }
        
        let eventMask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
        
        guard let eventTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(eventMask),
            callback: { (proxy, type, event, refcon) -> Unmanaged<CGEvent>? in
                let monitor = Unmanaged<KeyMonitor>.fromOpaque(refcon!).takeUnretainedValue()
                
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    print("Event Tap disabled. Re-enabling...")
                    if let tap = monitor.eventTap {
                        CGEvent.tapEnable(tap: tap, enable: true)
                        print("Event Tap Re-enabled.")
                    }
                    return nil
                }
                
                if type == .keyDown || type == .flagsChanged {
                    monitor.handleKeyEvent(event: event)
                }
                
                return Unmanaged.passRetained(event)
            },
            userInfo: UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        ) else {
            print("無法建立事件監聽 (Tap Creation Failed)")
            DispatchQueue.main.async {
                self.isMonitoring = false
            }
            return
        }
        
        self.eventTap = eventTap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: eventTap, enable: true)
        print("Event Tap Enabled Successfully")
        
        DispatchQueue.main.async {
            self.isMonitoring = true
            self.permissionError = false
        }
    }
    
    private func handleKeyEvent(event: CGEvent) {
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        
        if let key = keyCodeToString(keyCode: Int(keyCode)) {
            DispatchQueue.main.async {
                self.lastKeyEvent = KeyEvent(key: key, timestamp: Date())
            }
        }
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
            114: "Ins", 115: "Home", 116: "PgUp", 117: "Del", 119: "End", 121: "PgDn"
        ]
        return keyMap[keyCode]
    }
    
    func stopMonitoring() {
        if let eventTap = eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            if let runLoopSource = runLoopSource {
                CFRunLoopRemoveSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
            }
        }
    }
    
    deinit {
        stopMonitoring()
    }
}
