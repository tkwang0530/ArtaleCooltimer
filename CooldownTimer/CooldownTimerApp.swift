import SwiftUI

@main
struct CooldownTimerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    @StateObject private var skillManager = SkillManager()
    
    @AppStorage("uiScale") private var uiScale: Double = 1.0
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(skillManager)
        }
        .defaultSize(width: 400, height: 130)
        
        Window("設定", id: "settings") {
            SettingsView(uiScale: $uiScale)
                .environmentObject(skillManager)
        }
        .defaultSize(width: 520, height: 500)
    }
}

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem?
    var window: NSWindow?
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        
        setupStatusBar()
        
        if let window = NSApplication.shared.windows.first {
            self.window = window
            setupWindow(window)
        }
    }
    
    func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem?.button {
            button.image = NSImage(systemSymbolName: "timer", accessibilityDescription: "Skill Timer")
        }
        
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "顯示/隱藏視窗", action: #selector(toggleWindow), keyEquivalent: "h"))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "結束程式", action: #selector(quitApp), keyEquivalent: "q"))
        statusItem?.menu = menu
    }
    
    func setupWindow(_ window: NSWindow) {
        window.level = .floating
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        
        window.isOpaque = false
        window.backgroundColor = .clear
        
        window.styleMask = [.borderless]
        
        window.isMovableByWindowBackground = true
        
        window.hasShadow = false
    }
    
    @objc func toggleWindow() {
        guard let window = window else { return }
        if window.isVisible {
            window.orderOut(nil)
        } else {
            window.makeKeyAndOrderFront(nil)
            window.level = .floating
        }
    }
    
    @objc func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}
