import SwiftUI

struct ContentView: View {
    @EnvironmentObject var skillManager: SkillManager
    
    @StateObject private var keyMonitor = KeyMonitor()
    @AppStorage(SkillManager.uiScaleKey) private var uiScale: Double = 1.0
    @AppStorage(SkillManager.foregroundOnlyKey) private var foregroundOnly = false
    @AppStorage(SkillManager.gameBundleKey) private var gameBundle = ""
    @AppStorage("globalShortcutsEnabled") private var globalShortcutsEnabled = true
    @State private var foregroundBundle: String?
    @State private var isTimerWindowVisible = false
    
    @Environment(\.openWindow) var openWindow

    private let headerHeight: CGFloat = 32
    private let listBottomPadding: CGFloat = 12
    private let listTopPadding: CGFloat = 11
    private let tileSpacing: CGFloat = 16
    private let horizontalPadding: CGFloat = 10

    private var windowHeight: CGFloat {
        (headerHeight + SkillRow.height + (showsNotes ? SkillRow.noteRowHeight : 0) + listTopPadding + listBottomPadding) * uiScale
    }

    private var showsNotes: Bool {
        skillManager.skills.contains { $0.isEnabled && !$0.displayNote.isEmpty }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            headerView
            if skillManager.skills.contains(where: \.isEnabled) {
                skillListView
            } else {
                Button {
                    showSettings()
                } label: {
                    Label(skillManager.needsStarterChoice ? "選擇第一套配置" : "沒有啟用的計時器", systemImage: "gearshape")
                        .font(.system(size: 13 * uiScale))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .help("開啟按鍵設定")
                .frame(maxWidth: .infinity, minHeight: SkillRow.height * uiScale)
            }
            Spacer(minLength: 0)
        }
        .frame(height: windowHeight, alignment: .top)
        .ignoresSafeArea()
        .background(Color.black.opacity(0.85))
        .cornerRadius(12 * uiScale)
        .overlay(
            RoundedRectangle(cornerRadius: 12 * uiScale)
                .strokeBorder(Color.white.opacity(0.1), lineWidth: uiScale)
        )
        .onAppear {
            isTimerWindowVisible = true
            foregroundBundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
            keyMonitor.acceptsGlobalEvent = { [weak manager = skillManager, enabled = _globalShortcutsEnabled,
                                              foregroundOnly = _foregroundOnly, gameBundle = _gameBundle] in
                guard let manager else { return false }
                return KeyMonitor.shouldListen(enabled: enabled.wrappedValue, locked: manager.isInputLocked,
                    foregroundAllowed: SkillManager.allowsShortcut(foregroundOnly: foregroundOnly.wrappedValue, gameBundle: gameBundle.wrappedValue,
                        foregroundBundle: NSWorkspace.shared.frontmostApplication?.bundleIdentifier),
                    busy: manager.isEditingVoiceAlerts, hasShortcuts: manager.skills.contains { $0.isEnabled && !$0.key.isEmpty })
            }
            keyMonitor.onGlobalShortcut = { [weak manager = skillManager] key, pressedAt in
                manager?.triggerSkill(withKey: key,
                                      foregroundBundle: NSWorkspace.shared.frontmostApplication?.bundleIdentifier,
                                      pressedAt: pressedAt)
            }
            syncKeyboard()
            updateWindowSize()
        }
        .onDisappear {
            isTimerWindowVisible = false
            keyMonitor.stopMonitoring()
            keyMonitor.acceptsGlobalEvent = nil
            keyMonitor.onGlobalShortcut = nil
        }
        .onChange(of: shouldListen) { _ in syncKeyboard() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)) { notification in
            foregroundBundle = (notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
        }
        .onChange(of: skillManager.skills.count) { _ in
            updateWindowSize()
        }
        .onChange(of: uiScale) { _ in
            updateWindowSize()
        }
        .onChange(of: skillManager.skills.filter(\.isEnabled).count) { _ in
            updateWindowSize()
        }
        .onChange(of: showsNotes) { _ in
            updateWindowSize()
        }
    }

    private var pausesOutsideGame: Bool {
        !SkillManager.allowsShortcut(foregroundOnly: foregroundOnly, gameBundle: gameBundle, foregroundBundle: foregroundBundle)
    }

    private var keyboardStatus: String {
        if !globalShortcutsEnabled || !hasShortcuts { return "全域快捷鍵未啟用或尚未設定" }
        if skillManager.isInputLocked { return "已手動鎖定快捷鍵" }
        if pausesOutsideGame { return "遊戲不在前景：已暫停快捷鍵" }
        if skillManager.isEditingVoiceAlerts { return "設定中：已暫停快捷鍵" }
        if !keyMonitor.isMonitoring { return "監聽已停止：點擊授權或重試" }
        return "監聽中：點擊重新連線"
    }

    private var hasShortcuts: Bool {
        skillManager.skills.contains { $0.isEnabled && !$0.key.isEmpty }
    }

    private var shouldListen: Bool {
        KeyMonitor.shouldListen(enabled: isTimerWindowVisible && globalShortcutsEnabled,
            locked: skillManager.isInputLocked, foregroundAllowed: !pausesOutsideGame,
            busy: skillManager.isEditingVoiceAlerts, hasShortcuts: hasShortcuts)
    }

    private func syncKeyboard(requestPermission: Bool = false) {
        if shouldListen {
            keyMonitor.startMonitoring(automaticallyReconnect: true, requestPermission: requestPermission)
        } else {
            keyMonitor.stopMonitoring()
        }
    }
    
    private func updateWindowSize() {
        if let window = mainTimerWindow() {
            let headerBaseWidth: CGFloat = 285 * uiScale
            
            let visibleSkillsCount = CGFloat(skillManager.skills.filter(\.isEnabled).count)
            let skillsWidth = (visibleSkillsCount * SkillRow.width
                + max(0, visibleSkillsCount - 1) * tileSpacing
                + 2 * horizontalPadding) * uiScale
            
            let totalWidth = max(headerBaseWidth, skillsWidth)
            let newHeight = windowHeight
            
            let currentFrame = window.frame
            
            let oldTop = currentFrame.origin.y + currentFrame.height
            let newY = oldTop - newHeight
            
            window.setFrame(NSRect(x: currentFrame.origin.x, y: newY, width: totalWidth, height: newHeight), display: true)
        }
    }

    private func mainTimerWindow() -> NSWindow? {
        NSApp.windows.first { window in
            window.identifier?.rawValue != "settings" && window.title != "設定"
        }
    }

    private var headerView: some View {
        HStack(spacing: 10 * uiScale) {
            Image("ClockImage")
                .resizable()
                .renderingMode(.template)
                .foregroundColor(.white)
                .scaledToFit()
                .frame(width: 20 * uiScale, height: 20 * uiScale)
            
            Text(skillManager.profiles.first { $0.id == skillManager.activeProfileID }?.name ?? "Cooldown Timer")
                .font(.system(size: 14 * uiScale, weight: .semibold))
                .foregroundColor(.white)
                .lineLimit(1)
            
            Spacer()
            
            Button(action: {
                skillManager.resetAllCooldowns()
            }) {
                Image(systemName: "arrow.counterclockwise.circle.fill")
                    .foregroundColor(.white.opacity(0.8))
                    .font(.system(size: 14 * uiScale))
            }
            .help("重置全部倒數")
            .buttonStyle(.plain)
            
            Button(action: {
                skillManager.isInputLocked.toggle()
            }) {
                Image(systemName: skillManager.isInputLocked ? "lock.fill" : "lock.open.fill")
                    .foregroundColor(skillManager.isInputLocked ? .yellow : .white.opacity(0.8))
                    .font(.system(size: 14 * uiScale))
            }
            .help(skillManager.isInputLocked ? "已鎖定：點擊解鎖快捷鍵" : "未鎖定：點擊鎖定快捷鍵")
            .buttonStyle(.plain)
            
            if shouldListen && keyMonitor.permissionError {
                Button(action: reconnectKeyboard) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.red)
                        .font(.system(size: 14 * uiScale))
                }
                .help("點擊授權「輸入監控」或重新連線")
                .buttonStyle(.plain)
            } else {
                Button(action: reconnectKeyboard) {
                    Circle()
                        .fill(globalShortcutsEnabled && hasShortcuts && !shouldListen ? Color.orange :
                                (keyMonitor.isMonitoring ? Color.green : Color.gray))
                        .frame(width: 8 * uiScale, height: 8 * uiScale)
                        .padding(3 * uiScale)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(keyboardStatus)
                .accessibilityLabel("重新連線鍵盤監聽")
                .accessibilityValue(keyboardStatus)
            }
            
            Button(action: showSettings) {
                Image(systemName: "gearshape.fill")
                    .foregroundColor(.white.opacity(0.8))
                    .font(.system(size: 14 * uiScale))
            }
            .buttonStyle(.plain)
            
            Button(action: { NSApp.terminate(nil) }) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundColor(.red.opacity(0.8))
                    .font(.system(size: 14 * uiScale))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, horizontalPadding * uiScale)
        .frame(height: headerHeight * uiScale)
        .background(Color.black.opacity(0.01))
    }

    private func showSettings() {
        openWindow(id: "settings")
        DispatchQueue.main.async {
            if let window = NSApp.windows.first(where: { $0.identifier?.rawValue == "settings" || $0.title == "設定" }) {
                window.makeKeyAndOrderFront(nil)
                NSApp.activate(ignoringOtherApps: true)
            }
        }
    }
    
    private func reconnectKeyboard() {
        syncKeyboard(requestPermission: true)
    }

    private var skillListView: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: tileSpacing * uiScale) {
                ForEach(skillManager.skills.filter(\.isEnabled)) { skill in
                    SkillRow(skill: skill, scale: uiScale, showsNotes: showsNotes) {
                        skillManager.startWithoutShortcut(id: skill.id)
                    }
                }
            }
            .padding(.horizontal, horizontalPadding * uiScale)
            .padding(.top, listTopPadding * uiScale)
            .padding(.bottom, listBottomPadding * uiScale)
        }
    }
}


struct SkillRow: View {
    static let width: CGFloat = 76
    static let height: CGFloat = 104
    static let noteRowHeight: CGFloat = 24

    let skill: Skill
    let scale: Double
    let showsNotes: Bool
    let startWithoutShortcut: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum CountdownPhase {
        case ready, counting, warning, critical

        init(isActive: Bool, remaining: Double) {
            if !isActive { self = .ready }
            else if remaining > 0 && remaining <= 3.000001 { self = .critical }
            else if remaining > 0 && remaining <= 5.000001 { self = .warning }
            else { self = .counting }
        }

        var background: Color {
            switch self {
            case .ready: Color(red: 62.0 / 255, green: 71.0 / 255, blue: 65.0 / 255)
            case .counting: Color(red: 0.31, green: 0.17, blue: 0.17)
            case .warning, .critical: Color(red: 0.34, green: 0.23, blue: 0.14)
            }
        }

        var border: Color {
            switch self {
            case .ready: Color(red: 0.38, green: 0.68, blue: 0.49)
            case .counting: Color(red: 0.68, green: 0.30, blue: 0.30)
            case .warning, .critical: Color(red: 1, green: 0.80, blue: 0.47)
            }
        }

        var numberSize: CGFloat {
            switch self {
            case .warning: 23
            case .critical: 27
            default: 20
            }
        }

        var numberColor: Color {
            switch self {
            case .warning: Color(red: 1, green: 0.95, blue: 0.83)
            case .critical: .white
            default: Color(red: 1, green: 0.62, blue: 0.28)
            }
        }
    }

    private var phase: CountdownPhase {
        CountdownPhase(isActive: skill.isActive, remaining: skill.remainingTime)
    }

    private var secondsLabel: String {
        String(format: "%.0f", ceil(skill.remainingTime - 0.000001))
    }

    private var tileShape: RoundedRectangle { RoundedRectangle(cornerRadius: 8 * scale) }
    private var reminderInk: Color { Color(red: 1, green: 0.93, blue: 0.74) }
    private var reminderBackground: Color { Color(red: 0.26, green: 0.17, blue: 0.08) }
    private var noteFill: Color { Color(red: 1, green: 0.81, blue: 0.51) }
    private var reminderStroke: Color { Color(red: 1, green: 0.92, blue: 0.70) }
    private var rippleColor: Color { Color(red: 1, green: 0.67, blue: 0.24) }
    
    var body: some View {
        VStack(spacing: 0) {
            timerContent
                .frame(height: Self.height * scale)

            if showsNotes {
                ZStack(alignment: .top) {
                    if !skill.displayNote.isEmpty {
                        Text(skill.displayNote)
                            .font(.system(size: 15 * scale, weight: .bold))
                            .foregroundColor(Color(red: 0.18, green: 0.13, blue: 0.05))
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .padding(.horizontal, 3 * scale)
                            .frame(width: 66 * scale, height: 20 * scale)
                            .background(
                                noteFill,
                                in: RoundedRectangle(cornerRadius: 4 * scale)
                            )
                    }
                }
                .frame(height: Self.noteRowHeight * scale, alignment: .top)
            }
        }
        .frame(width: Self.width * scale)
        .background(skill.isAwaitingShortcut ? reminderBackground : phase.background, in: tileShape)
        .overlay {
            if skill.isAwaitingShortcut {
                tileShape.strokeBorder(reminderStroke, lineWidth: 2.5 * scale)
                if !reduceMotion {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                        let cycle = context.date.timeIntervalSinceReferenceDate / 1.65
                        ripple(progress: cycle - floor(cycle))
                        let offset = cycle + 0.5
                        ripple(progress: offset - floor(offset))
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            } else if phase == .critical && !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                    let wave = (1 + cos(context.date.timeIntervalSinceReferenceDate * .pi / 1.05)) / 2
                    criticalBorder(glow: 0.18 + 0.30 * wave)
                }
            } else if phase == .critical {
                criticalBorder(glow: 0.28)
            } else {
                tileShape.strokeBorder(phase.border, lineWidth: (phase == .warning ? 1.65 : 1.25) * scale)
            }
        }
        .help(skill.isAwaitingShortcut ? "\(skill.name)：\(skill.key.isEmpty ? "點擊確認" : "按 \(skill.key)")重新倒數" : skill.name)
        .accessibilityElement(children: skill.key.isEmpty ? .contain : .ignore)
        .accessibilityLabel(skill.key.isEmpty ? skill.name : "\(skill.name)，\(skill.key)")
        .accessibilityValue(skill.isAwaitingShortcut ? "有待確認的提醒" :
                            skill.isActive ? "剩餘 \(secondsLabel) 秒" : "就緒")
        .accessibilityHint(skill.displayNote)
    }

    private func ripple(progress: Double) -> some View {
        let distance = (1.5 + 6.5 * progress) * scale
        let ring = RoundedRectangle(cornerRadius: 8 * scale + distance).inset(by: -distance)
        return ring
            .stroke(rippleColor, lineWidth: 2.8 * scale)
            .overlay { ring.stroke(reminderStroke, lineWidth: 1.2 * scale) }
            .opacity(pow(1 - progress, 0.8))
    }

    private func criticalBorder(glow: Double) -> some View {
        tileShape
            .strokeBorder(phase.border, lineWidth: 1.85 * scale)
            .shadow(color: phase.border.opacity(glow), radius: 3 * scale)
    }

    private var timerContent: some View {
        VStack(spacing: 4 * scale) {
            Group {
                if skill.key.isEmpty {
                    Button(action: startWithoutShortcut) {
                        Image(systemName: skill.isAwaitingShortcut ? "checkmark" : "play.fill")
                    }
                    .buttonStyle(.plain)
                    .disabled(skill.isActive)
                    .accessibilityLabel(skill.isAwaitingShortcut ? "確認並重新倒數" : "開始倒數")
                    .help(skill.isAwaitingShortcut ? "確認並重新倒數" : "開始倒數")
                } else {
                    Text(skill.key)
                }
            }
                .font(.system(size: 14 * scale, weight: .bold, design: .monospaced))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, 4 * scale)
                .frame(minWidth: 25 * scale, maxWidth: 64 * scale, minHeight: 24 * scale, maxHeight: 24 * scale)
                .fixedSize(horizontal: true, vertical: false)
                .background(Color(red: 0.18, green: 0.38, blue: 0.58))
                .cornerRadius(4 * scale)

            Group {
                if let iconData = skill.iconData {
                    SkillIcon(data: iconData, size: 36 * scale, cornerRadius: 4 * scale).equatable()
                } else {
                    Text(skill.name)
                        .font(.system(size: 14 * scale, weight: .semibold))
                        .foregroundColor(skill.isAwaitingShortcut ? reminderInk : .white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.65)
                        .multilineTextAlignment(.center)
                }
            }
            .frame(width: 64 * scale, height: 36 * scale)
            
            // Keep the status slot fixed while allowing the larger glyphs to draw within the card.
            Color.clear
                .frame(width: 64 * scale, height: 24 * scale)
                .overlay {
                    if skill.isActive {
                        Text(secondsLabel)
                            .font(.system(size: phase.numberSize * scale, weight: .bold, design: .monospaced))
                            .foregroundColor(phase.numberColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if skill.isAwaitingShortcut {
                        Image(systemName: "bell")
                            .font(.system(size: 19 * scale, weight: .semibold))
                            .foregroundColor(reminderInk)
                            .accessibilityHidden(true)
                    } else {
                        Text("就緒")
                            .font(.system(size: 12 * scale))
                            .foregroundColor(Color(red: 0.82, green: 0.91, blue: 0.84))
                    }
                }
        }
    }
}





extension View {
    func animateForever() -> some View {
        self.onAppear {
            withAnimation(Animation.linear(duration: 0.8).repeatForever()) {
            }
        }
    }
}
