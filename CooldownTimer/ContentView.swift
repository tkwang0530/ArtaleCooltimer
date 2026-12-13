import SwiftUI

struct ContentView: View {
    @EnvironmentObject var skillManager: SkillManager
    
    @StateObject private var keyMonitor = KeyMonitor()
    @AppStorage("uiScale") private var uiScale: Double = 1.0
    
    @Environment(\.openWindow) var openWindow
    
    var body: some View {
        VStack(spacing: 0) {
            headerView
            skillListView
            Spacer(minLength: 0)
        }
        .frame(height: 130 * uiScale, alignment: .top)
        .ignoresSafeArea()
        .background(Color.black.opacity(0.85))
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.1), lineWidth: 1)
        )
        .onAppear {
            keyMonitor.startMonitoring()
            updateWindowSize()
        }
        .onChange(of: keyMonitor.lastKeyEvent) { newKeyEvent in
            skillManager.triggerSkill(withKey: newKeyEvent.key)
        }
        .onChange(of: skillManager.skills.count) { _ in
            updateWindowSize()
        }
        .onChange(of: uiScale) { _ in
            updateWindowSize()
        }
        .onChange(of: skillManager.skills.filter { $0.isVisible }.count) { _ in
            updateWindowSize()
        }
    }
    
    private func updateWindowSize() {
        if let window = mainTimerWindow() {
            let headerBaseWidth: CGFloat = 205 * uiScale
            
            let visibleSkillsCount = CGFloat(skillManager.skills.filter { $0.isVisible }.count)
            let skillsWidth = visibleSkillsCount * (70 + 8) * uiScale + (20 * uiScale)
            
            let totalWidth = max(headerBaseWidth, skillsWidth)
            let newHeight = 130 * uiScale
            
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
            
            Text("Cooldown Timer")
                .font(.headline)
                .foregroundColor(.white)
            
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
            
            if keyMonitor.permissionError {
                Button(action: { keyMonitor.startMonitoring() }) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.red)
                }
                .help("權限錯誤：點擊重試")
                .buttonStyle(.plain)
            } else if keyMonitor.isMonitoring {
                Circle()
                    .fill(Color.green)
                    .frame(width: 8 * uiScale, height: 8 * uiScale)
                    .help("監聽中")
            } else {
                Circle()
                    .fill(Color.gray)
                    .frame(width: 8 * uiScale, height: 8 * uiScale)
            }
            
            Button(action: {
                openWindow(id: "settings")
                DispatchQueue.main.async {
                    if let settingsWindow = NSApp.windows.first(where: { $0.identifier?.rawValue == "settings" || $0.title == "設定" }) {
                        settingsWindow.makeKeyAndOrderFront(nil)
                        NSApp.activate(ignoringOtherApps: true)
                    }
                }
            }) {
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
        .padding(.horizontal, 10 * uiScale)
        .padding(.vertical, 8 * uiScale)
        .background(Color.black.opacity(0.01))
    }
    
    private var skillListView: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8 * uiScale) {
                ForEach(skillManager.skills.filter { $0.isVisible }) { skill in
                    SkillRow(skill: skill, scale: uiScale)
                }
            }
            .padding(.horizontal, 10 * uiScale)
            .padding(.bottom, 10 * uiScale)
        }
    }
}


struct SkillRow: View {
    let skill: Skill
    let scale: Double
    
    var body: some View {
        VStack(spacing: 4 * scale) {
            HStack(spacing: 3 * scale) {
                if let iconData = skill.iconData {
                    SkillIcon(data: iconData, size: 24 * scale).equatable()
                }

                Text(skill.key)
                    .font(.system(size: 14 * scale, weight: .bold, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 4 * scale)
                    .frame(minWidth: 25 * scale, minHeight: 24 * scale)
                    .background(Color.blue.opacity(0.5))
                    .cornerRadius(4 * scale)
            }
            .frame(height: 24 * scale)
            
            ZStack {
                if skill.isActive {
                    Text(String(format: "%.0f", skill.remainingTime))
                        .font(.system(size: 20 * scale, weight: .bold, design: .monospaced))
                        .foregroundColor(.orange)
                } else {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20 * scale))
                        .foregroundColor(.green)
                }
            }
            .frame(height: 25 * scale)
            
            Text(skill.name)
                .font(.system(size: 10 * scale))
                .foregroundColor(.white.opacity(0.8))
                .lineLimit(1)
                .frame(width: 50 * scale)
        }
        .padding(8 * scale)
        .frame(width: 70 * scale, height: 80 * scale)
        .background(skill.isActive ? Color.red.opacity(0.2) : Color.white.opacity(0.1))
        .cornerRadius(8 * scale)
        .overlay(
            RoundedRectangle(cornerRadius: 8 * scale)
                .stroke(skill.isActive ? Color.red.opacity(0.5) : Color.clear, lineWidth: 1)
        )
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
